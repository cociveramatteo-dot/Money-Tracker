#!/usr/bin/env python3
"""Supabase FINTO per provare l'app Android sull'emulatore senza toccare il cloud reale.

Uso:  python3 scripts/fake-supabase.py [porta=54321]
App:  ./gradlew installDebug -PsupabaseUrl=http://10.0.2.2:54321 -PsupabaseKey=chiave-finta
Utenti di prova (password «password1»): demo@test.it (normale), unconfirmed@test.it («Email not confirmed»), limit@test.it (429).
Altri indirizzi: registrazione normale (mail di conferma finta); auto@test.it si registra e accede subito.
Variabili: FAKE_LATENCY=secondi (ritardo di ogni risposta), FAKE_DOWN=1 (risponde 503 a tutto).
FAKE_NO_E2E=1 nasconde le tabelle E2E. FAKE_FAIL_AFTER=N risponde 503 dopo N scritture REST riuscite.
FAKE_NO_SPLITS=1 imita Supabase senza lo script S-80d (niente spese divise: tabelle 404, vault solo 5 kind).
Stato solo in memoria: riavviando il server si riparte da zero. Non fa nessuna chiamata verso l'esterno.
"""
import base64, hashlib, json, os, sys, time, uuid
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from datetime import datetime, timedelta, timezone
from threading import Lock
from urllib.parse import urlparse, parse_qs

USERS = {"demo@test.it": "password1", "unconfirmed@test.it": "password1", "limit@test.it": "password1"}
IDS = {e: str(uuid.uuid5(uuid.NAMESPACE_DNS, e)) for e in USERS}
TABLES = {}     # tabella -> {chiave primaria: riga}
TOKENS = {}     # access token -> email
LOG = []
E2E_TABLES = {"mt_e2e", "mt_vault"}
E2E_KINDS = ("account", "transaction", "budget", "goal", "rule", "split", "split_payment")
SPLIT_KINDS = {"split": "mt_splits", "split_payment": "mt_split_payments"}
SPLIT_TABLES = set(SPLIT_KINDS.values())
PLAIN_TABLES = {"mt_accounts", "mt_transactions", "mt_budgets", "mt_goals", "mt_recurring_rules"} | SPLIT_TABLES
UUID_COLUMNS = {"id", "user_id", "account_id", "expense_transaction_id", "split_id", "participant_id",
                "transaction_id", "rule_id"}
KIND_CHECK = 400, {"code": "23514",
                   "message": 'new row for relation "mt_vault" violates check constraint "mt_vault_kind_check"'}
UNAVAILABLE = 503, {"message": "service unavailable"}


class FakeServer(ThreadingHTTPServer):
    def __init__(self, address, handler):
        super().__init__(address, handler)
        self.data_lock = Lock()
        fail_after = os.environ.get("FAKE_FAIL_AFTER")
        self.fail_after = int(fail_after) if fail_after else None
        self.writes = 0

    def writes_exhausted(self):
        return self.fail_after is not None and self.writes >= self.fail_after


def eq_filter(query, column):
    value = query.get(column, [""])[0]
    return value[3:] if value.startswith("eq.") else None


def e2e_state(row):
    return TABLES.get("mt_e2e", {}).get(row.get("user_id", "").lower(), {}).get("state")


def e2e_error(message):
    return 400, {"code": "P0001", "message": message}


def no_splits():
    return os.environ.get("FAKE_NO_SPLITS") == "1"


def known_kinds():
    return E2E_KINDS[:5] if no_splits() else E2E_KINDS


def has_rows(table, uid):
    return any(row["user_id"].lower() == uid for row in TABLES.get(table, {}).values())


def split_pending(uid, key_id):
    """Q7: il vault ha spese divise ma la tabella in chiaro è vuota (app vecchia che disattiva)."""
    vault_kinds = {row.get("kind") for row in TABLES.get("mt_vault", {}).values()
                   if row["user_id"].lower() == uid and row.get("key_id") == key_id}
    return any(kind in vault_kinds and not has_rows(table, uid) for kind, table in SPLIT_KINDS.items())


def money(value):
    """Come numeric(15,2): arrotondamento half-up a 2 decimali."""
    return float(Decimal(str(value)).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP))


def timestamp(value):
    return datetime.fromisoformat(value.replace("Z", "+00:00"))


def same_generation(first, second):
    if first == second:
        return True
    try:
        return timestamp(first) == timestamp(second)
    except (AttributeError, ValueError):
        return False


def session(email, providers=None):
    uid = IDS.setdefault(email, str(uuid.uuid5(uuid.NAMESPACE_DNS, email)))
    token = "at-" + uuid.uuid4().hex
    TOKENS[token] = email
    provs = providers or ["email"]
    identities = [{"provider": p, "provider_id": f"{p}-{uid}", "id": f"{p}-{uid}"} for p in provs]
    return {"access_token": token, "token_type": "bearer", "expires_in": 3600, "refresh_token": "rt-" + email,
            "user": {"id": uid, "email": email, "identities": identities,
                     "created_at": datetime.utcnow().strftime("%Y-%m-%dT%H:%M:%SZ")}}


def decode_jwt_payload(jwt_str):
    parts = (jwt_str or "").split(".")
    if len(parts) != 3 or not parts[1]:
        return None
    b64 = parts[1].replace("-", "+").replace("_", "/")
    rem = len(b64) % 4
    if rem == 1:
        return None
    if rem:
        b64 += "=" * (4 - rem)
    try:
        return json.loads(base64.b64decode(b64).decode("utf-8"))
    except Exception:
        return None


class H(BaseHTTPRequestHandler):
    def log_message(self, fmt, *a):
        sys.stderr.write("[fake-supabase] " + fmt % a + "\n")

    def send(self, status, body=b"", extra=None):
        if isinstance(body, (dict, list)):
            body = json.dumps(body).encode()
        if os.environ.get("FAKE_LATENCY"):
            time.sleep(float(os.environ["FAKE_LATENCY"]))
        self.send_response(status)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        for k, v in (extra or {}).items():
            self.send_header(k, v)
        self.end_headers()
        self.wfile.write(body)

    def body(self):
        n = int(self.headers.get("Content-Length") or 0)
        return json.loads(self.rfile.read(n) or b"{}") if n else {}

    def user_email(self):
        auth = self.headers.get("Authorization", "")
        return TOKENS.get(auth.replace("Bearer ", ""))

    def table_request(self, table, method, query, uid, body):
        if self.server.writes_exhausted():
            return UNAVAILABLE
        if table in E2E_TABLES and os.environ.get("FAKE_NO_E2E") == "1":
            return 404, {"code": "PGRST205", "message": "Could not find the table"}
        if table in SPLIT_TABLES and no_splits():
            return 404, {"code": "PGRST205", "message": "Could not find the table"}

        pk = "user_id" if table == "mt_e2e" else "id"
        rows = TABLES.setdefault(table, {})
        user_filter = eq_filter(query, "user_id")
        kind_filter = eq_filter(query, "kind")
        columns = ("key_id", "state", "updated_at") if table == "mt_e2e" else ("key_id",) if table == "mt_vault" else ()
        key_filter = query.get("key_id", [""])[0]
        excluded_key = key_filter[4:] if method == "GET" and table == "mt_vault" and key_filter.startswith("neq.") else None
        metadata_filters = {
            column: eq_filter(query, column) for column in columns
            if column in query and (column != "key_id" or excluded_key is None)
        }
        preferences = {value.strip() for value in self.headers.get("Prefer", "").split(",")}

        def matches(row):
            return (
                (user_filter is None or row["user_id"].lower() == user_filter.lower())
                and (kind_filter is None or row.get("kind") == kind_filter)
                and (excluded_key is None or row.get("key_id") not in (None, excluded_key))
                and all(value is not None and (
                    same_generation(row.get(column), value) if column == "updated_at" else row.get(column) == value
                )
                        for column, value in metadata_filters.items())
            )

        def mutation_response(changed):
            if table != "mt_e2e" or "return=representation" not in preferences:
                return 204, b""
            columns = query.get("select", ["*"])[0]
            if columns != "*":
                changed = [{column: row.get(column) for column in columns.split(",")} for row in changed]
            return 200, changed

        if method == "GET":
            mine = [
                row for _, row in sorted(rows.items())
                if row["user_id"].lower() == uid and matches(row)
            ]
            a, b = (int(x) for x in self.headers.get("Range", "0-999").split("-"))
            page = [
                {
                    key: value.lower() if key in UUID_COLUMNS and isinstance(value, str) else value
                    for key, value in row.items()
                }
                for row in mine[a:b + 1]
            ]
            if "select" in query and query["select"][0] != "*":
                cols = query["select"][0].split(",")
                page = [{c: r.get(c) for c in cols} for r in page]
            return (206 if len(mine) > b + 1 else 200), page
        if method == "POST":
            incoming = body if isinstance(body, list) else [body]
            if table in PLAIN_TABLES and any(str(row.get("user_id", "")).lower() != uid for row in incoming):
                return 403, {"code": "42501",
                             "message": f'new row violates row-level security policy for table "{table}"'}
            if table in PLAIN_TABLES and any(e2e_state(row) in {"migrating", "active"} for row in incoming):
                return 400, {"code": "P0001", "message": "bt_e2e_active"}
            if table == "mt_vault":
                metadata = TABLES.get("mt_e2e", {}).get(uid, {})
                if any(row.get("user_id", "").lower() != uid or not row.get("key_id")
                       or row["key_id"] != metadata.get("key_id")
                       or metadata.get("state") not in {"migrating", "active"} for row in incoming):
                    return e2e_error("bt_e2e_key_mismatch")
                if any(row.get("kind") not in known_kinds() for row in incoming):
                    return KIND_CHECK
            if table == "mt_split_payments":
                try:
                    amounts = [money(row["amount"]) for row in incoming]
                except (KeyError, TypeError, InvalidOperation):
                    return 400, {"code": "22P02", "message": "invalid input syntax for type numeric"}
                if any(abs(amount) >= 1e12 for amount in amounts):
                    return 400, {"code": "23514", "message":
                                 'new row for relation "mt_split_payments" violates check constraint'}
                incoming = [{**row, "amount": amount} for row, amount in zip(incoming, amounts)]
            updates = {row[pk].lower(): row for row in incoming}
            if table == "mt_e2e":
                duplicate = rows.keys() & updates.keys() or len(updates) != len(incoming)
                if duplicate and "resolution=merge-duplicates" not in preferences:
                    return 409, {"code": "23505", "message": "duplicate key value violates unique constraint"}
                if any(rows[key].get("state") == "migrating" and updates[key].get("state") == "active"
                       for key in rows.keys() & updates.keys()):
                    return e2e_error("bt_e2e_use_activate")
            if table == "mt_transactions":
                for row in updates.values():
                    if "account_id" in row:
                        row["account_link_cleared"] = row["account_id"] is None
            rows.update(updates)
            return 201, b""
        if method == "PATCH" and table == "mt_e2e" and user_filter is not None:
            row = rows.get(uid)
            if row is not None and matches(row):
                if row.get("state") == "migrating" and body.get("state") == "active":
                    return e2e_error("bt_e2e_use_activate")
                rows[uid] = {**row, **body, pk: row[pk]}
                return mutation_response([rows[uid]])
            return mutation_response([])
        if method == "DELETE":
            id_filter = query.get("id", [""])[0]
            if (
                ("user_id" in query and user_filter is None)
                or ("kind" in query and kind_filter is None)
                or (id_filter and pk != "id")
            ):
                return 204, b""
            ids = None
            if id_filter.startswith("in.(") and id_filter.endswith(")"):
                ids = {value.lower() for value in id_filter[4:-1].split(",")}
            elif id_filter.startswith("eq."):
                ids = {id_filter[3:].lower()}
            candidates = []
            if ids is not None or (not id_filter and (user_filter is not None or kind_filter is not None)):
                # Le DELETE per soli id già esistenti conservano il comportamento del server finto.
                legacy_ids = table not in E2E_TABLES and user_filter is None and kind_filter is None
                candidates = [
                    key for key, row in rows.items()
                    if (ids is None or key in ids) and matches(row)
                    and (legacy_ids or row["user_id"].lower() == uid)
                ]
            if table in PLAIN_TABLES and any(e2e_state(rows[key]) == "migrating" for key in candidates):
                return 400, {"code": "P0001", "message": "bt_e2e_migrating"}
            if table == "mt_e2e" and any(rows[key].get("state") == "migrating" for key in candidates):
                return e2e_error("bt_e2e_use_rollback")
            if table == "mt_e2e" and not no_splits() and any(
                rows[key].get("state") == "disabling" and split_pending(key, rows[key].get("key_id"))
                for key in candidates
            ):
                return e2e_error("bt_e2e_split_pending")
            if table == "mt_vault":
                metadata = TABLES.get("mt_e2e", {}).get(uid, {})
                if metadata.get("state") == "disabling" and any(
                    rows[key].get("key_id") == metadata.get("key_id") for key in candidates
                ):
                    return e2e_error("bt_e2e_vault_locked")
            if table == "mt_accounts":
                for row in TABLES.get("mt_transactions", {}).values():
                    if (row.get("account_id") or "").lower() in candidates:
                        row["account_id"] = None
                        row["account_link_cleared"] = False
            return mutation_response([rows.pop(key) for key in candidates])
        return 404, {"message": "not found " + urlparse(self.path).path}

    def repair_account_links(self, uid, body):
        if e2e_state({"user_id": uid}) in {"migrating", "active"}:
            return e2e_error("bt_e2e_active")
        transactions = TABLES.get("mt_transactions", {})
        accounts = TABLES.get("mt_accounts", {})
        for transaction_id, account_id in body.get("links", {}).items():
            row = transactions.get(transaction_id.lower())
            account = accounts.get(account_id.lower())
            if (row and row["user_id"].lower() == uid and row.get("account_link_cleared") is False
                    and (row.get("account_id") or "").lower() not in accounts
                    and account and account["user_id"].lower() == uid):
                row["account_id"] = account["id"]
                row["account_link_cleared"] = False
        return 204, b""

    def activate_e2e(self, uid, body):
        row = TABLES.get("mt_e2e", {}).get(uid)
        key_id = body.get("p_key_id")
        if (not row or row.get("state") != "migrating" or not key_id
                or row.get("key_id") != key_id
                or not same_generation(row.get("updated_at"), body.get("p_from_generation"))):
            return e2e_error("bt_e2e_state_changed")
        generation = body.get("p_to_generation")
        try:
            timestamp(generation)
        except (AttributeError, ValueError):
            return 400, {"code": "22007", "message": "invalid generation"}
        counts = body.get("p_counts") or {}
        actual = dict.fromkeys(known_kinds(), 0)
        for record in TABLES.get("mt_vault", {}).values():
            if record.get("user_id", "").lower() == uid and record.get("key_id") == key_id:
                actual[record["kind"]] += 1
        for kind in known_kinds():
            if kind in SPLIT_KINDS and kind not in counts:
                # Q6: un'app senza spese divise attiva solo se non lascia spese divise in chiaro.
                if has_rows(SPLIT_KINDS[kind], uid):
                    return e2e_error("bt_e2e_counts")
                continue
            if actual[kind] != counts.get(kind, 0):
                return e2e_error("bt_e2e_counts")
        row.update(state="active", updated_at=generation)
        return 204, b""

    def rollback_e2e(self, uid, body):
        metadata = TABLES.get("mt_e2e", {})
        row = metadata.get(uid)
        key_id = body.get("p_key_id")
        if (not row or row.get("state") != "migrating" or not key_id
                or row.get("key_id") != key_id
                or not same_generation(row.get("updated_at"), body.get("p_generation"))):
            return e2e_error("bt_e2e_state_changed")
        del metadata[uid]
        vault = TABLES.get("mt_vault", {})
        for record_id in [record_id for record_id, record in vault.items()
                          if record["user_id"].lower() == uid and record.get("key_id") == key_id]:
            del vault[record_id]
        return 204, b""

    def route(self, method):
        if os.environ.get("FAKE_DOWN") or self.server.writes_exhausted():
            return self.send(*UNAVAILABLE)
        u = urlparse(self.path); q = parse_qs(u.query)
        if u.path == "/auth/v1/token":
            b = self.body()
            if q.get("grant_type") == ["refresh_token"]:
                email = b.get("refresh_token", "")[3:]
                return self.send(200, session(email)) if email else self.send(400, {"msg": "Invalid Refresh Token"})
            if q.get("grant_type") == ["id_token"]:
                provider = (b.get("provider") or "").lower()
                id_token = b.get("id_token") or ""
                raw_nonce = b.get("nonce") or ""
                if provider not in {"google", "apple"}:
                    return self.send(400, {"code": 400, "msg": "Unsupported provider"})
                claims = decode_jwt_payload(id_token)
                if not claims or not raw_nonce:
                    return self.send(400, {"code": 400, "msg": "Invalid id token"})
                expected_hash = hashlib.sha256(raw_nonce.encode("utf-8")).hexdigest()
                if claims.get("nonce") != expected_hash:
                    return self.send(400, {"code": 400, "msg": "Passed nonce and nonce in id_token should either both exist or not"})
                email = claims.get("email") or f"{provider}-demo@test.it"
                if email == "banned@test.it":
                    return self.send(403, {"code": 403, "error_code": "user_banned", "msg": "User is banned"})
                return self.send(200, session(email, providers=[provider]))
            email, pw = b.get("email", ""), b.get("password", "")
            if email == "limit@test.it":
                return self.send(429, {"code": 429, "error_code": "over_request_rate_limit", "msg": "Request rate limit reached"})
            if email == "unconfirmed@test.it":
                return self.send(400, {"code": 400, "error_code": "email_not_confirmed", "msg": "Email not confirmed"})
            if USERS.get(email) != pw:
                return self.send(400, {"code": 400, "error_code": "invalid_credentials", "msg": "Invalid login credentials"})
            return self.send(200, session(email))
        if u.path == "/auth/v1/signup":
            b = self.body(); email, pw = b.get("email", ""), b.get("password", "")
            if "@" not in email:
                return self.send(400, {"code": 400, "error_code": "email_address_invalid", "msg": "Unable to validate email address: invalid format"})
            if email in USERS:
                return self.send(422, {"code": 422, "error_code": "user_already_exists", "msg": "User already registered"})
            if len(pw) < 6:
                return self.send(422, {"code": 422, "error_code": "weak_password", "msg": "Password should be at least 6 characters."})
            USERS[email] = pw
            if email == "auto@test.it":
                return self.send(200, session(email))
            return self.send(200, {"id": str(uuid.uuid4()), "email": email, "confirmation_sent_at": "2026-11-23T10:00:00Z"})
        if u.path == "/auth/v1/health":
            return self.send(200, {"status": "ok"})
        if u.path == "/auth/v1/recover":
            return self.send(200, {})
        if u.path == "/auth/v1/logout":
            return self.send(204)
        if method == "POST" and u.path == "/rest/v1/rpc/report_trial_start":
            email = self.user_email()
            if not email:
                return self.send(401, {"message": "not_authenticated"})
            uid = IDS[email].lower()
            body = self.body()
            raw_started = body.get("p_started")
            if raw_started is None:
                return self.send(400, {"message": "invalid"})
            now_dt = datetime.now(timezone.utc)
            try:
                parsed = datetime.fromisoformat(str(raw_started).replace("Z", "+00:00"))
            except Exception:
                return self.send(400, {"message": "invalid timestamp"})
            min_dt = now_dt - timedelta(days=400)
            clamped = min(max(parsed, min_dt), now_dt)
            with self.server.data_lock:
                ents = TABLES.setdefault("mt_entitlements", {})
                row = ents.get(uid) or {"user_id": uid}
                existing_raw = row.get("trial_started_at")
                if existing_raw:
                    existing_dt = datetime.fromisoformat(existing_raw.replace("Z", "+00:00"))
                    final_dt = min(existing_dt, clamped)
                else:
                    final_dt = clamped
                final_iso = final_dt.isoformat().replace("+00:00", "Z")
                row["trial_started_at"] = final_iso
                row["updated_at"] = now_dt.isoformat().replace("+00:00", "Z")
                ents[uid] = row
            return self.send(200, json.dumps(final_iso).encode())
        if method == "POST" and u.path == "/functions/v1/verify-purchase":
            email = self.user_email()
            if not email:
                return self.send(401, {"error": "invalid_token"})
            uid = IDS[email].lower()
            body = self.body()
            platform = body.get("platform")
            now_iso = datetime.now(timezone.utc).isoformat().replace("+00:00", "Z")
            if platform == "apple":
                jws = str(body.get("jws") or "").strip()
                if not jws:
                    return self.send(400, {"error": "missing_jws"})
                ref = body.get("originalTransactionId") or hashlib.sha256(jws.encode()).hexdigest()[:24]
                token_sha = None
            elif platform == "google":
                pid = str(body.get("productId") or "").strip()
                tok = str(body.get("purchaseToken") or "").strip()
                if pid != "bucktrail.full" or not tok:
                    return self.send(400, {"error": "invalid_google_purchase"})
                ref = body.get("orderId") or ("GPA." + hashlib.sha256(tok.encode()).hexdigest()[:16])
                token_sha = hashlib.sha256(tok.encode()).hexdigest()
            else:
                return self.send(400, {"error": "unsupported_platform"})
            with self.server.data_lock:
                ents = TABLES.setdefault("mt_entitlements", {})
                for other_uid, existing in ents.items():
                    if other_uid != uid and (
                        existing.get("purchase_ref") == ref
                        or (token_sha and existing.get("purchase_token_sha") == token_sha)
                    ):
                        return self.send(409, {"error": "already_linked"})
                row = ents.get(uid) or {"user_id": uid}
                row.update(
                    purchase_store=platform,
                    purchase_ref=ref,
                    purchase_token_sha=token_sha,
                    purchased_at=now_iso,
                    revoked_at=None,
                    environment="sandbox",
                    updated_at=now_iso,
                )
                ents[uid] = row
            return self.send(200, {"state": "full"})
        e2e_rpc = {
            "/rest/v1/rpc/mt_e2e_activate": self.activate_e2e,
            "/rest/v1/rpc/mt_e2e_rollback": self.rollback_e2e,
            "/rest/v1/rpc/mt_repair_transaction_accounts": self.repair_account_links,
        }.get(u.path)
        if method == "POST" and e2e_rpc:
            email = self.user_email()
            if not email:
                return self.send(401, {"message": "JWT expired"})
            if os.environ.get("FAKE_NO_E2E") == "1" and u.path.startswith("/rest/v1/rpc/mt_e2e_"):
                return self.send(404, {"code": "PGRST202", "message": "Could not find the function"})
            body = self.body()
            # Condivide il lock con le mutazioni REST e con l'altra transizione.
            with self.server.data_lock:
                result = UNAVAILABLE if self.server.writes_exhausted() else e2e_rpc(IDS[email].lower(), body)
                if result[0] == 204:
                    self.server.writes += 1
            return self.send(*result)
        if u.path == "/rest/v1/rpc/delete_own_account":
            email = self.user_email()
            with self.server.data_lock:
                if self.server.writes_exhausted():
                    result = UNAVAILABLE
                else:
                    for t in TABLES.values():
                        for k in [k for k, r in t.items() if r.get("user_id", "").lower() == IDS.get(email, "").lower()]:
                            del t[k]
                    USERS.pop(email, None)
                    self.server.writes += 1
                    result = 204, b""
            return self.send(*result)
        if u.path.startswith("/rest/v1/mt_"):
            table = u.path.rsplit("/", 1)[1]
            email = self.user_email()
            if not email:
                return self.send(401, {"message": "JWT expired"})
            uid = IDS.get(email, "").lower()
            if table == "mt_entitlements":
                if method != "GET":
                    return self.send(403, {"code": "42501", "message": "new row violates row-level security policy"})
                with self.server.data_lock:
                    row = TABLES.get("mt_entitlements", {}).get(uid)
                    return self.send(200, [row] if row else [])
            body = self.body() if method in {"POST", "PATCH"} else None
            with self.server.data_lock:
                result = self.table_request(table, method, q, uid, body)
                if method != "GET" and 200 <= result[0] < 300:
                    self.server.writes += 1
            return self.send(*result)
        return self.send(404, {"message": "not found " + u.path})

    def do_GET(self): self.route("GET")
    def do_POST(self): self.route("POST")
    def do_PATCH(self): self.route("PATCH")
    def do_DELETE(self): self.route("DELETE")


if __name__ == "__main__":
    port = int(sys.argv[1]) if len(sys.argv) > 1 else 54321
    with FakeServer(("127.0.0.1", port), H) as server:
        port = server.server_port
        print(f"Supabase FINTO su http://127.0.0.1:{port} (emulatore: http://10.0.2.2:{port})", file=sys.stderr)
        server.serve_forever()

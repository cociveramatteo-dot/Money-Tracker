#!/usr/bin/env python3
"""Prove HTTP del fake Supabase per le spese divise (S-80d). Richiede solo la libreria standard."""

import importlib.util
from pathlib import Path
import unittest

_spec = importlib.util.spec_from_file_location("e2e_tests", Path(__file__).with_name("test-fake-supabase-e2e.py"))
e2e = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(e2e)
KEY, VAULT, E2E = e2e.KEY, e2e.VAULT, e2e.E2E

SPLITS = "/rest/v1/mt_splits"
PAYMENTS = "/rest/v1/mt_split_payments"
NO_TABLE = {"code": "PGRST205", "message": "Could not find the table"}
KIND_CHECK = {"code": "23514",
              "message": 'new row for relation "mt_vault" violates check constraint "mt_vault_kind_check"'}
COUNTS = {"code": "P0001", "message": "bt_e2e_counts"}
PENDING = {"code": "P0001", "message": "bt_e2e_split_pending"}
EXPENSE = "AAAAAAAA-0000-4000-8000-000000000001"
PARTICIPANTS = '[{"id":"B0000000-0000-4000-8000-000000000002","name":"Luca","share":26.60}]'


class FakeSupabaseSplitTests(unittest.TestCase):
    # Riusa gli aiuti delle prove E2E senza ereditarne i test.
    start_server = e2e.FakeSupabaseE2ETests.start_server
    stop_server = staticmethod(e2e.FakeSupabaseE2ETests.stop_server)
    request = e2e.FakeSupabaseE2ETests.request
    login = e2e.FakeSupabaseE2ETests.login
    seed_metadata = e2e.FakeSupabaseE2ETests.seed_metadata
    activate = e2e.FakeSupabaseE2ETests.activate

    def split(self, uid, split_id="C0000000-0000-4000-8000-00000000000A"):
        return {"id": split_id, "user_id": uid, "expense_transaction_id": EXPENSE, "direction": "credit",
                "schema_version": 1, "mode": "equal", "include_me": True, "participants": PARTICIPANTS,
                "archived_at": None, "rule_id": None, "created_at": "2026-11-29T10:00:00Z"}

    def payment(self, uid, amount=10):
        return {"id": "D0000000-0000-4000-8000-00000000000B", "user_id": uid,
                "split_id": "C0000000-0000-4000-8000-00000000000A",
                "participant_id": "B0000000-0000-4000-8000-000000000002", "kind": "payment",
                "amount": amount, "transaction_id": "E0000000-0000-4000-8000-00000000000C",
                "date": "2026-11-29T10:00:00Z", "created_at": "2026-11-29T10:00:00Z"}

    def vault_row(self, uid, kind, row_id="V1"):
        return {"id": row_id, "user_id": uid, "kind": kind, "key_id": KEY, "payload": "bt1.X"}

    def test_round_trip_lowercase_participants_and_amount(self):
        self.start_server()
        uid, token = self.login()
        self.assertEqual(self.request("POST", SPLITS, [self.split(uid.upper())], token=token), (201, None))
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid, "26.605")], token=token), (201, None))
        status, [split] = self.request("GET", SPLITS, token=token)
        self.assertEqual(status, 200)
        self.assertEqual(split["participants"], PARTICIPANTS)
        self.assertEqual(split["id"], split["id"].lower())
        self.assertEqual(split["expense_transaction_id"], EXPENSE.lower())
        status, [payment] = self.request("GET", PAYMENTS, token=token)
        self.assertEqual(payment["amount"], 26.61)
        for column in ("id", "split_id", "participant_id", "transaction_id"):
            self.assertEqual(payment[column], payment[column].lower())
        self.assertEqual(
            self.request("POST", PAYMENTS, [self.payment(uid, -0.005)], token=token), (201, None))
        self.assertEqual(self.request("GET", PAYMENTS, token=token)[1][0]["amount"], -0.01)
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid, "x")], token=token)[0], 400)
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid, 1e12)], token=token)[0], 400)

    def test_rls_other_user_and_two_splits_same_expense(self):
        self.start_server()
        uid, token = self.login()
        other_uid, other_token = self.login(second_user=True)
        rows = [self.split(uid, "C0000000-0000-4000-8000-000000000001"),
                self.split(uid, "C0000000-0000-4000-8000-000000000002")]
        self.assertEqual(self.request("POST", SPLITS, rows, token=token), (201, None))
        self.assertEqual(len(self.request("GET", SPLITS, token=token)[1]), 2)
        self.assertEqual(self.request("GET", SPLITS, token=other_token), (200, []))
        status, body = self.request("POST", SPLITS, [self.split(uid, "C0000000-0000-4000-8000-000000000003")],
                                    token=other_token)
        self.assertEqual((status, body["code"]), (403, "42501"))
        self.assertEqual(len(self.request("GET", SPLITS, token=token)[1]), 2)
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid)], token=other_token)[0], 403)

    def test_guard_active_and_migrating(self):
        self.start_server()
        uid, token = self.login()
        self.assertEqual(self.request("POST", SPLITS, [self.split(uid)], token=token), (201, None))
        self.seed_metadata(uid, token, state="migrating")
        for path, row in ((SPLITS, self.split(uid)), (PAYMENTS, self.payment(uid))):
            self.assertEqual(self.request("POST", path, [row], token=token), (400, e2e.ACTIVE))
        self.assertEqual(self.request("DELETE", SPLITS + "?user_id=eq." + uid, token=token), (400, e2e.MIGRATING))
        self.assertEqual(len(self.request("GET", SPLITS, token=token)[1]), 1)

    def test_guard_active_rejects_plain_split_writes(self):
        self.start_server()
        uid, token = self.login()
        self.seed_metadata(uid, token, state="active")
        self.assertEqual(self.request("POST", SPLITS, [self.split(uid)], token=token), (400, e2e.ACTIVE))
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid)], token=token), (400, e2e.ACTIVE))

    def test_vault_kinds(self):
        self.start_server()
        uid, token = self.login()
        self.seed_metadata(uid, token)
        rows = [self.vault_row(uid, "split", "V1"), self.vault_row(uid, "split_payment", "V2")]
        self.assertEqual(self.request("POST", VAULT, rows, token=token), (201, None))
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "debt", "V3")], token=token),
                         (400, KIND_CHECK))
        self.assertEqual(len(self.request("GET", VAULT, token=token)[1]), 2)

    def test_no_splits_mode(self):
        self.start_server(FAKE_NO_SPLITS="1")
        uid, token = self.login()
        for method, body in (("GET", None), ("POST", [self.split(uid)]), ("DELETE", None)):
            self.assertEqual(self.request(method, SPLITS + "?user_id=eq." + uid, body, token=token),
                             (404, NO_TABLE))
        self.assertEqual(self.request("GET", PAYMENTS, token=token), (404, NO_TABLE))
        self.seed_metadata(uid, token)
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "split")], token=token),
                         (400, KIND_CHECK))
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "goal")], token=token), (201, None))
        self.assertEqual(self.activate(token, counts={"goal": 1}), (204, None))

    def test_activate_with_and_without_split_counts(self):
        self.start_server()
        uid, token = self.login()
        self.seed_metadata(uid, token)
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "split")], token=token), (201, None))
        self.assertEqual(self.activate(token, counts={"split": 0, "split_payment": 0}), (400, COUNTS))
        # Senza chiavi nuove e senza righe in chiaro: app vecchia, i kind nuovi non si contano.
        self.assertEqual(self.activate(token, counts={"goal": 0}), (204, None))

    def test_activate_new_app_counts_splits(self):
        self.start_server()
        uid, token = self.login()
        self.seed_metadata(uid, token)
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "split")], token=token), (201, None))
        self.assertEqual(self.activate(token, counts={"split": 1, "split_payment": 0}), (204, None))

    def test_activate_old_app_with_plain_splits_fails(self):
        self.start_server()
        uid, token = self.login()
        self.assertEqual(self.request("POST", PAYMENTS, [self.payment(uid)], token=token), (201, None))
        self.seed_metadata(uid, token)
        self.assertEqual(self.activate(token, counts={}), (400, COUNTS))
        self.assertEqual(self.activate(token, counts={"split": 0}), (400, COUNTS))
        self.assertEqual(self.request("GET", E2E, token=token)[1][0]["state"], "migrating")

    def test_disabling_delete_split_pending(self):
        self.start_server()
        uid, token = self.login()
        self.seed_metadata(uid, token)
        self.assertEqual(self.request("POST", VAULT, [self.vault_row(uid, "split")], token=token), (201, None))
        self.assertEqual(self.activate(token, counts={"split": 1, "split_payment": 0}), (204, None))
        self.assertEqual(self.request("PATCH", E2E + "?user_id=eq." + uid, {"state": "disabling"},
                                      token=token), (204, None))
        self.assertEqual(self.request("DELETE", E2E + "?user_id=eq." + uid, token=token), (400, PENDING))
        self.assertEqual(self.request("POST", SPLITS, [self.split(uid)], token=token), (201, None))
        self.assertEqual(self.request("DELETE", E2E + "?user_id=eq." + uid, token=token), (204, None))
        self.assertEqual(self.request("GET", E2E, token=token), (200, []))

    def test_delete_own_account_empties_split_tables(self):
        self.start_server()
        uid, token = self.login()
        other_uid, other_token = self.login(second_user=True)
        for user, user_token in ((uid, token), (other_uid, other_token)):
            self.assertEqual(self.request("POST", SPLITS, [self.split(user, "C" + user[1:])], token=user_token),
                             (201, None))
            self.assertEqual(self.request("POST", PAYMENTS, [{**self.payment(user), "id": "D" + user[1:]}],
                                          token=user_token), (201, None))
        self.assertEqual(self.request("POST", "/rest/v1/rpc/delete_own_account", {}, token=token), (204, None))
        # L'utente rinasce con lo stesso id (uuid5 dell'email): le sue tabelle devono essere vuote.
        self.assertEqual(self.request("POST", "/auth/v1/signup", {"email": "demo@test.it", "password": "password1"})[0],
                         200)
        new_uid, new_token = self.login()
        self.assertEqual(new_uid, uid)
        self.assertEqual(self.request("GET", SPLITS, token=new_token), (200, []))
        self.assertEqual(self.request("GET", PAYMENTS, token=new_token), (200, []))
        self.assertEqual(len(self.request("GET", SPLITS, token=other_token)[1]), 1)
        self.assertEqual(len(self.request("GET", PAYMENTS, token=other_token)[1]), 1)


if __name__ == "__main__":
    unittest.main(verbosity=2)

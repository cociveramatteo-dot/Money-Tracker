# Bring-your-own-key / user-owned aggregator accounts for EU bank connections (state as of Nov 2026)

## 1. How open-source / indie finance apps connect EU banks, and with whose credentials

### Takeaway
In 2026 the dominant pattern in self-hosted EU finance apps is "bring your own key": the end user creates their own aggregator application, mostly **Enable Banking** now that GoCardless closed sign-ups, and pastes the App ID plus private key into a self-hosted server. Paid "bridge" services (Synci, Lunch Flow) are the alternative: the user pays a few euro a month and the app only receives a token.

### Cited Findings
- Actual Budget lists these bank-sync providers: Akahu (NZ), **Enable Banking (European banks)**, **GoCardless BankAccountData (EU, "not accepting new accounts")**, SimpleFIN Bridge (North American banks), and Pluggy.ai (Brazil). Users "must supply your own API credentials". Bank sync "only works with actual-server", and the bank sync keys "are stored on the server" outside end-to-end encryption. — [Actual docs: Connecting Your Bank](https://actualbudget.org/docs/advanced/bank-sync/)
- Actual Budget's Enable Banking integration was merged on May 11, 2026 (PR #7345) and is still marked "experimental". It was built because GoCardless Bank Account Data was discontinued (issues #5445, #5505) and supersedes the earlier PR #5570. — [GitHub PR #7345](https://github.com/actualbudget/actual/pull/7345); [Actual search summary / docs](https://actualbudget.org/docs/advanced/bank-sync/enable-banking)
- Actual's Enable Banking setup: the user signs in at enablebanking.com, creates a **Production** application, sets the redirect URL to `https://<own-domain>/enablebanking/auth_callback`, links their own bank accounts in the Enable Banking interface, then pastes the App ID and uploads the credential (private-key) file under More → Bank Sync. — [Actual docs: Enable Banking](https://actualbudget.org/docs/advanced/bank-sync/enable-banking)
- Community project "enable-actual" imports EU transactions into Actual via Enable Banking. It recommends one Enable Banking application **per bank**. — [GitHub 2manyvcos/enable-actual](https://github.com/2manyvcos/enable-actual)
- Firefly III Data Importer has tutorials for GoCardless and for Enable Banking. In the Enable Banking flow, "you will only be able to access bank accounts that you have explicitly linked in the Enable Banking portal"; skipping the linking step means no accounts are returned. — [Firefly III docs: Enable Banking](https://docs.firefly-iii.org/tutorials/data-importer/eb/) (page returned 403 on direct fetch; content seen via search snippet); [Firefly GoCardless docs](https://docs.firefly-iii.org/how-to/data-importer/import/gocardless/)
- The Firefly III GoCardless page still describes the API as free for personal use and warns that GoCardless "may revoke your access or charge money at any moment". It may be out of date about the sign-up closure. — [Firefly III docs GoCardless](https://docs.firefly-iii.org/how-to/data-importer/import/gocardless/)
- **Synci** (paid bridge): it now acts as a **SimpleFIN data source** and has a dedicated Actual Budget destination, covering "2,900+ banks across Europe and New Zealand" through PSD2. A Notion listing shows pricing **per connected bank**: from €2/month billed yearly (Basic, sync every 6 h) or €4.33/month billed yearly (Pro, every 2 h, merchant names, 2 years of history). Not verified on Synci's own pricing page. — [Synci changelog July 25, 2026](https://synci.featurebase.app/changelog/connect-your-bank-to-actual-budget-and-simplefin-powered-apps); [Notion connections: Synci](https://www.notion.com/en-gb/connections/synci)
- **Lunch Flow** (paid bridge, has added Actual Budget support): an older changelog gives £5/month for 4 connections plus £1 per extra connection. Other snippets show £29.99/year and $34.99/year for a 2-connection plan. The figures conflict and the current price is unverified. — [Lunch Flow changelog Sep 2025](https://lunchflow.featurebase.app/changelog/actual-budget-support-and-new-website-pages-dart); [Lunch Flow changelog Aug 2025](https://lunchflow.featurebase.app/changelog/new-subscription-payment-currencies-reduced-annual-plans-custom-sync-start); [Lunch Flow BudgetLite request](https://lunchflow.featurebase.app/p/lower-priced-tier-for-2-connections-budgetlite-plan)
- open-banking.io presents itself as a GoCardless alternative with no certificate required and a free tier plus paid plans (author bio: €3/month). The source is a promotional article by an affiliated author. — [DEV Community article](https://dev.to/johnfrandsen/gocardless-bank-account-data-alternatives-what-to-use-when-signups-are-disabled-326d)
- Sure (the Maybe fork) has a SimpleFIN integration page describing SimpleFIN as a Plaid alternative for **US** accounts. Maybe had a community discussion requesting a GoCardless connector (#141). — [Mintlify: Sure SimpleFIN](https://www.mintlify.com/we-promise/sure/integrations/simplefin); [Maybe discussion #141](https://www.GitHub.com/maybe-finance/maybe/discussions/141)

### Inferences
- Through Synci, SimpleFIN-compatible apps (Actual, Sure) can reach EU banks indirectly. SimpleFIN becomes a generic "token protocol" while Synci holds the aggregator licence relationship.
- No major open-source app found ships a shared developer key for EU banks. Every one pushes the credential burden onto the user, or onto a paid bridge the user subscribes to.

### Gaps
- I did not verify current bank-connection methods for Ghostfolio (likely none: it is market data only), Budget Zero, Lunch Money EU, Beancount/fava importers, or Home Assistant. Not researched within the call budget.
- I did not confirm whether Sure has native Enable Banking or GoCardless support in 2026.

## 2. Enable Banking free "restricted mode" for personal use: exact terms, limits, Italian banks

### Takeaway
Yes. Enable Banking's Terms (updated Jan 9, 2026) make the Control Panel and API **free of charge**. In Production, use is limited to "Linked Accounts" (your own accounts, whitelisted through the "Activate by linking accounts" flow) and to "evaluation purposes or the personal use of private individuals". Any business use, or making the API accessible to third parties, needs a paid contract.

### Cited Findings
- Exact wording in the Terms: "Use of the Control Panel and the API under these Terms is free of charge." "Use of the API in the Production Environment is limited to Linked Accounts" and "is available solely for evaluation purposes or for the personal use of private individuals." "The number of Linked Accounts per Application may be limited." **Terms last updated January 9, 2026.** — [Enable Banking Terms](https://enablebanking.com/terms)
- The Terms prohibit any attempt to "distribute, disclose, or make accessible to any third party or otherwise commercially exploit the Control Panel and the API". They also state: "These Terms do not grant any right or license to use the API for any business or professional purpose." Business users get only a transitional evaluation allowance until written notice. Enable Banking "may terminate your access … at any time in the event of misuse". — [Enable Banking Terms](https://enablebanking.com/terms)
- The Terms contain no clause on using a third-party app or software with your own credentials. The user must "keep credentials secure, and protect any private keys". — [Enable Banking Terms](https://enablebanking.com/terms)
- Whitelisting your own accounts works in four steps:
  1. Register a production application. It starts as "Inactive".
  2. Click "Activate by linking accounts".
  3. Go through Enable Banking's authorization page and then the bank's SCA.
  4. Accept the end-user terms.

  The application then becomes "active in restricted mode", and "you can only fetch data from accounts linked to the application." It stays restricted until a full production agreement is signed. — [Enable Banking docs: Linked accounts](https://enablebanking.com/docs/api/linked-accounts/)
- Registration needs an Enable Banking Control Panel account and an uploaded public certificate, i.e. a key pair the user generates; the API uses JWTs signed with the private key. Production registration asks for a description, a GDPR contact email, and privacy and terms URLs. Sandbox and production apps cannot be transferred between environments. — [Enable Banking API reference](https://enablebanking.com/docs/api/reference/)
- Bank consent lasts at most 90 days, and some banks allow less. After that the user must reauthorize. — [Actual docs: Enable Banking](https://actualbudget.org/docs/advanced/bank-sync/enable-banking); [PR #7345](https://github.com/actualbudget/actual/pull/7345)
- Actual forwards PSU (end-user IP) headers "to avoid the 4-requests-per-day limit under PSD2". Without them, banks may limit how often data is fetched. — [PR #7345](https://github.com/actualbudget/actual/pull/7345); [Actual docs](https://actualbudget.org/docs/advanced/bank-sync/enable-banking)
- Enable Banking claims 2,700+ banks across 30 European countries. — [Enable Banking site via search](https://enablebanking.com/)
- **Italian banks:**
  - **Intesa Sanpaolo** uses a redirect flow with SCA in the Intesa Sanpaolo Mobile app; app switch is supported but not automatic. It was listed as a newly added integration in the April 2026 changelog.
  - **UniCredit** uses a redirect flow with SCA by SMS OTP or push notification; there is no automatic app switch.
  - UniCredit, Banca Mediolanum and Crédit Agricole do not expose **credit card** accounts over open banking.

  — [Enable Banking: Open Banking specifics in Italy](https://enablebanking.com/docs/markets/it/); [Enable Banking changelog April 2026](https://enablebanking.com/blog/2026/05/14/enable-banking-changelog-april-2026)
- **Fineco** is unclear. Fineco's developer FAQ says "Open Finance is not currently offered by Fineco", while Yapily documents a Fineco connector that requires eIDAS certificates. — [Fineco dev portal FAQ](https://devportal.finecobank.com/faq); [Yapily Fineco](https://docs.yapily.com/institution-configurations/italy/Fineco)
- Enable Banking announced an Italian partnership with A-Tono (Oct 2025). — [Enable Banking blog](https://enablebanking.com/blog/2025/10/14/enable-banking-atono-open-banking-italy-partnership)
- Known data quirk reported in Actual: some debit transactions arrived as credits from Enable Banking. Enable Banking was investigating. — [PR #7345](https://github.com/actualbudget/actual/pull/7345)

### Inferences
- The free tier is legally the **end user's own** relationship with Enable Banking, which is licensed as the AISP. An app that only provides software, where the user registers the app, holds the key and links only their own accounts, appears to fit "personal use of private individuals". The developer never touches the API under their own account.
- Risk: the clause against making the API "accessible to any third party" and the "may limit Linked Accounts" wording give Enable Banking room to shut this down. If a commercial app markets this as a feature at scale, Enable Banking could treat it as circumvention of commercial pricing.
- One application per bank (as enable-actual suggests) or one per user both work. Actual's design allows a single app per server.

### Gaps
- I found no published numeric limit on Linked Accounts per application.
- I could not fetch Enable Banking's full ASPSP list, so coverage is unconfirmed for PayPal, Revolut, N26, Hype, Trade Republic, Fineco and BancoPosta. Check https://enablebanking.com/open-banking-apis or the `/aspsps` API.
- I found no Enable Banking statement endorsing or forbidding apps that instruct users to self-register.

## 3. GoCardless Bank Account Data (ex-Nordigen): sign-up closure

### Takeaway
GoCardless stopped accepting new Bank Account Data sign-ups around **July 2025**, and existing accounts continue to work. The source for this is Actual's docs plus user reports; I found no official GoCardless press release.

### Cited Findings
- Actual's docs say GoCardless stopped accepting new Bank Account Data accounts from July 2025, and that "if you are an existing user, your account should continue to work". — [Actual docs: GoCardless](https://actualbudget.org/docs/advanced/bank-sync/gocardless/); [Actual bank sync overview](https://actualbudget.org/docs/advanced/bank-sync/)
- On the Invoice Ninja forum, a user reports that GoCardless confirmed it no longer offers the Nordigen API to new customers. — [Invoice Ninja forum](https://forum.invoiceninja.com/t/gocardless-nordigen-service-no-longer-available-alternative-needed/22576)
- A DEV article points to a `new-signups-disabled` page and says "Existing users can continue", with no sunset date. The author has a vendor affiliation. — [DEV Community](https://dev.to/johnfrandsen/gocardless-bank-account-data-alternatives-what-to-use-when-signups-are-disabled-326d)
- GoCardless's "announcement" page only concerns the legacy Nordigen product, discontinued on 18 Dec 2023. — [GoCardless announcement](https://gocardless.com/bank-account-data/announcement)
- A GoCardless marketing page still shows a free tier of 50 requisitions/month. It is probably stale. — [GoCardless personal finance page](https://gocardless.com/bank-account-data/personal-finance)

### Inferences
- GoCardless is not a viable BYOK route for **new** users of a 2026 app.

### Gaps
- I found no official GoCardless statement or end-of-life date for existing free accounts.

## 4. SimpleFIN Bridge: EU coverage and price

### Takeaway
SimpleFIN Bridge itself serves **North American** banks at $1.50/month or $15/year (up to 25 institutions and 25 apps). It does not cover Italian banks directly, but Synci now provides EU banks as a SimpleFIN data source.

### Cited Findings
- The official site prices SimpleFIN Bridge at $1.50/month or $15/year for up to 25 institutions and 25 apps. An older page said 50¢ per bank per month. — [SimpleFIN Bridge](https://bridge.simplefin.org)
- Actual describes SimpleFIN Bridge as covering "North American banks". — [Actual docs](https://actualbudget.org/docs/advanced/bank-sync/)
- Synci is a SimpleFIN data source covering 2,900+ banks in Europe and NZ (July 2026). — [Synci changelog](https://synci.featurebase.app/changelog/connect-your-bank-to-actual-budget-and-simplefin-powered-apps)

### Inferences
- Supporting the SimpleFIN protocol (a setup token exchanged for an access URL, then simple HTTPS GETs) is the lowest-friction way for an app to reach EU banks via Synci. The user pays Synci directly and the developer pays nothing. It is technically easy to do on-device because there is no OAuth redirect and no key signing.

### Gaps
- I did not verify Synci's Italian bank list or exact current price on its own site.

## 5. Legality, ToS and app-store risks

### Takeaway
Under the BYOK model the end user contracts directly with a licensed AISP (Enable Banking) for their own data, so the app developer does not provide an account information service and needs no PSD2 licence. The real risks are aggregator ToS (Enable Banking's ban on third-party access and commercial exploitation) and UX complexity, not PSD2 itself. I found no specific app-store precedent.

### Cited Findings
- Enable Banking's free terms cover only "personal use of private individuals" and prohibit making the API accessible to third parties or commercially exploiting it. Termination for misuse is at Enable Banking's discretion. — [Enable Banking Terms](https://enablebanking.com/terms)
- To activate, the user must accept "the end-user terms of Enable Banking API usage" during linking. The user is therefore the contracting party. — [Enable Banking linked accounts](https://enablebanking.com/docs/api/linked-accounts/)
- Firefly docs warn that GoCardless "may revoke your access or charge money at any moment", showing these free tiers carry no stability guarantees. — [Firefly docs GoCardless](https://docs.firefly-iii.org/how-to/data-importer/import/gocardless/)

### Inferences
- A paid commercial iOS app that markets "connect your bank for free with your own Enable Banking key" sits in a grey zone. The user is personally using their own app registration, but the developer profits from a workflow built on a free tier meant for individuals. Open-source, self-hosted tools (Actual, Firefly) have done this openly since 2025–2026 without reported enforcement. That is weak evidence of tolerance, not a permission.
- Safer framing: the app supports "Enable Banking (your own account)" as an advanced, opt-in import source. Do not bundle a shared key, and do not proxy other users' data through the developer's own registration.
- If the developer's own registration were used for everyone, the developer would be making the API accessible to third parties, which needs a paid contract (per the Terms). The Salt Edge quote noted in project history shows such contracts cost ≥€1,000/month.
- App Store: an app that only stores a user-supplied key in the Keychain and calls a licensed AISP is not obviously problematic. Apple's finance guidelines mainly target lending and crypto. Not verified.

### Gaps
- I found no legal opinion (EBA, Banca d'Italia) on BYOK apps. I found no reports of Enable Banking deactivating restricted apps used through third-party software.
- I found no App Store review cases involving BYOK open-banking apps.

## 6. Technical feasibility on-device (iOS, no backend, E2E sync) and UX friction

### Takeaway
It is feasible but awkward. Enable Banking auth is a JWT signed client-side with the user's RSA private key (doable in Swift/CryptoKit or Security.framework) and plain REST calls, so no server is strictly needed. The main obstacle is the **https-only redirect URL**: a self-hosted-free iOS app needs a Universal Link on a domain the app controls, or an ASWebAuthenticationSession callback scheme, and Enable Banking rejects non-https schemes. UX friction is high: about 10 steps outside the app plus re-consent every ≤90 days.

### Cited Findings
- Enable Banking accepts only `https://` redirect URLs. Actual's desktop app `app://` URL is rejected, so users must do linking in a browser. — [Actual docs: Enable Banking](https://actualbudget.org/docs/advanced/bank-sync/enable-banking)
- Actual's server signs JWTs with the App ID and private key. Enable Banking redirects to the server's `/auth_callback`, where the code is exchanged for a session. — [PR #7345](https://github.com/actualbudget/actual/pull/7345)
- Actual stores the bank-sync secrets on the server, **not** under E2E encryption. — [Actual docs](https://actualbudget.org/docs/advanced/bank-sync/)
- Consent must be renewed every ≤90 days, which requires full reauthorization. Existing transactions are kept. — [Actual docs: Enable Banking](https://actualbudget.org/docs/advanced/bank-sync/enable-banking)
- PSD2 limits unattended fetches to about 4/day per account unless the PSU's IP is forwarded, i.e. the user is "present". — [PR #7345](https://github.com/actualbudget/actual/pull/7345)
- Italian banks need SCA in their own apps with **no automatic app switch** (UniCredit, Intesa). The user must manually switch to the bank app and back. — [Enable Banking Italy specifics](https://enablebanking.com/docs/markets/it/)
- Registration requires generating a key pair and uploading the public certificate, plus GDPR email and privacy/terms URLs for production. — [Enable Banking API reference](https://enablebanking.com/docs/api/reference/)

### Inferences
- **On-device architecture:** the user's private key goes in the iOS Keychain, the app signs JWTs locally, and it calls `api.enablebanking.com` directly. For the redirect, the user registers a redirect URL such as `https://<app-domain>/eb/callback`, served as a Universal Link (apple-app-site-association) so iOS reopens the app with the code. This needs a static domain owned by the developer, not a backend. Alternatively, the user copies the code from the browser back into the app. If the user registers their own app, they would have to enter the developer's callback domain, which is feasible as a fixed string. Transactions are stored locally and synced via an E2E-encrypted channel (e.g. CloudKit private DB). No developer server sees the data.
- Because the 4/day PSD2 limit applies to background fetches, an on-device app that syncs when opened, with the user present and the device's own IP, actually fits PSD2 better than a server does.
- UX friction:
  - creating an Enable Banking account;
  - generating or downloading the key/certificate (on iPhone, file handling is painful);
  - filling in the production form (privacy URL, GDPR email);
  - entering the redirect URL;
  - linking each bank with SCA;
  - importing the key into the app;
  - re-consenting every 90 days.

  This is realistic only for tech-savvy users. It should be an "advanced" option, with CSV/statement import or a paid bridge (Synci via SimpleFIN) as the mainstream path.
- On the SimpleFIN/Synci route, the user pastes one setup token and the app does HTTPS GETs. Friction is minimal and it fully works on-device, but the user pays about €2–4/bank/month to Synci.

### Gaps
- I did not verify whether Enable Banking's Control Panel lets a user generate keys in-browser or requires uploading a self-generated certificate on mobile.
- I did not test whether Enable Banking accepts a redirect URL on a domain the registering user does not own (relevant if every user must enter the developer's Universal Link domain).
- No iOS-native app was found that already implements Enable Banking BYOK on-device.

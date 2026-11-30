# Regulatory routes for a solo developer in Italy to access bank account data (AIS) — PSD2 / PSD3-PSR / FiDA, state as of Nov 2026

Research date: 2026-11-30. Some sources date from 2017–2019 (marked "older"). Some pages (openbankingtracker.com) returned HTTP 429, so only the search snippets were used for them.

## 1. AISP registration in Italy (Banca d'Italia, art. 114-septies co. 2-bis TUB / D.Lgs. 11/2010)

### Takeaway
A natural person or sole trader (ditta individuale) **cannot** be registered as an AISP in Italy. The AISP must be a company (S.p.A., S.a.p.A., S.r.l. or cooperative) with its head office in Italy. A natural person can only act as the founder who files the application after signing the company's articles. There is no minimum initial capital beyond company law (S.r.l.s. from €1), but the AISP needs professional indemnity insurance (PII), at least roughly **€100,000/year of cover** under the EBA formula, plus a full programme of activity, governance and internal controls (including a board of statutory auditors), and ICT/security requirements. Banca d'Italia has **90 days** from a complete application to decide.

### Cited Findings
- AIS-only providers register in a special section of the payment institutions (IP) register under art. 114-septies, co. 2-bis TUB. Registration requires a civil liability insurance policy or a comparable guarantee — [Catenacci & Sanna, DirittoBancario 2019 (older, on the Banca d'Italia Provvedimento of 23 July 2019)](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- Applicants: "(i) il soggetto, persona fisica o giuridica, che intende costituire in Italia un AISP". The application is filed "dopo la stipula dell'atto costitutivo e prima di dare corso al procedimento di iscrizione nel registro delle imprese". So a natural person can only be the *founder* of a company — [same source](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- Conditions Banca d'Italia checks: "adozione della forma di società per azioni, di società in accomandita per azioni, di società a responsabilità limitata o di società cooperativa"; registered and head office in Italy; programme of activity with business plan, organisational structure and description of the AIS (contracts, account access, authentication and consent); fit-and-proper managers (art. 26 TUB, with lighter competence criteria); PII; no impediments to supervision — [same source](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- Banca d'Italia's current IP page confirms the legal-form list (S.p.A., S.a.p.A., S.r.l., cooperativa) and the PII obligation for IPs providing AIS/PIS. It also requires starting operations within 12 months of registration and joining the ADR system (art. 128-bis TUB, i.e. Arbitro Bancario Finanziario). Natural persons are not mentioned as eligible — [Banca d'Italia – Istituti di pagamento](https://www.bancaditalia.it/compiti/vigilanza/accesso-mercato/istituti-pagamento/index.html)
- Capital: the IP minimum initial capital does not apply to AIS-only firms. Only company-law minimums apply: €50,000 for an S.p.A., €10,000 for an S.r.l., and as low as €1 for an S.r.l. semplificata. No prudential own-funds requirements, no safeguarding of funds, no fraud-statistics systems — [DirittoBancario 2019](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- Internal controls: there is no "subjective" exemption for AISPs. Annexes A and C of the Provvedimento (governance, internal controls, ICT and security risk) apply proportionately, and the *collegio sindacale* must report irregularities to Banca d'Italia — [same source](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- Timeline: Banca d'Italia "rilascia o nega l'autorizzazione entro 90 giorni dalla data di ricevimento della domanda, corredata della richiesta documentazione". Registration lapses if operations do not start within 12 months. Authorisation is revoked if activity stops for more than 6 months. The AISP may use agents (art. 128-quater TUB) and passport to other EU states — [same source](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- PII amount (EBA/GL/2017/08, applicable since 13 Jan 2018), computed as risk profile + type of activity + size of activity:
  - **Risk profile** = number of accessed accounts (40% of the first 10,000 accounts, then decreasing slices). If the result is below €50,000, it is set to **€50,000**.
  - **Type of activity** = €0 for AIS-only, but **+€50,000** if the firm also has non-payment business, unless that business is covered separately.
  - **Size of activity** = number of AIS clients (40% of the first 100 clients, then decreasing slices). If the result is below €50,000, it is set to **€50,000**.
  - Values are expressed "as a figure per year".
  - [EBA Guidelines on PII under PSD2 (EBA/GL/2017/08)](https://www.eba.europa.eu/sites/default/files/documents/10180/1956339/49190ea4-ff21-4702-abd0-6cc2a3d75b22/Guidelines%20on%20PII%20under%20PSD2%20%28EBA-GL-2017-08%29_EN.pdf)
- An EBA Q&A gives a first-year example of €150,000 based on points 5.4, 5.7 and 7.4 of the guidelines — [EBA Q&A 2025_7317 (via search snippet)](https://www.eba.europa.eu/single-rule-book-qa/qna/view/publicId/2025_7317)

### Inferences
- Minimum PII for a small new AIS-only company ≈ €50k (risk) + €0 (type) + €50k (size) = **€100,000 of annual cover**, or **€150,000** if the company also sells other things (for example the paid app itself), unless that business is ring-fenced.
- Realistic total effort is a newly incorporated S.r.l./S.r.l.s. plus: business plan, internal control framework, ICT security policy, fit-and-proper documentation, a collegio sindacale or auditor, PII, ABF membership, ongoing supervisory reporting and QWAC/QSealC certificates. In practice this needs specialist legal/compliance advisors. Advisory costs were not found in reliable sources; market estimates in the tens of thousands of euros are plausible, but **not verified**.
- Not feasible for a solo developer with no company or VAT number.

### Gaps
- No public Banca d'Italia figure for application fees (none mentioned on the IP page). No reliable 2025–2026 quote for AISP PII premiums in Italy.
- I could not verify whether the 2019 Provvedimento has since been amended in ways relevant to AISPs. PSD3 will replace this regime: see section 5.
- The Banca d'Italia register currently lists few Italian AISPs. I did not count them.

## 2. Agent of a licensed AISP / "licence-as-a-service" / partner models

### Takeaway
PSD2 lets an AISP register **agents** (art. 128-quater TUB in Italy). The principal remains fully responsible and must notify and register the agent with its supervisor. In practice, though, aggregators offer "unlicensed client / partner" contracts where the developer uses the aggregator's API **under the aggregator's licence**: the aggregator is the AISP towards the end user, and the developer is its business customer. These deals are commercial B2B contracts. Typically they require a company, and they are not cheap for small players.

### Cited Findings
- An Italian AISP can use agents to promote and conclude contracts for payment services (art. 128-quater, co. 1 and 6 TUB), notified to Banca d'Italia, and agents are listed in the register — [DirittoBancario 2019](https://www.dirittobancario.it/sites/default/files/allegati/catenacci_m._e_sanna_p._la_disciplina_degli_aisp_nelle_nuove_disposizioni_di_vigilanza_della_banca_ditalia_2019.pdf)
- In the UK model (older, 2018), the principal registers the agent with the regulator, keeps responsibility for the agent's compliance, and users must be told about the agency arrangement — [Kemp Little (older)](https://www.kemplittle.com/blog/open-banking-and-the-aisp-agent-views-on-the-fcas-proposed-guidance/)
- UK Treasury view (older): the AISP that holds the contract with the customer for account access is the one that must be registered — [Pinsent Masons (older)](https://www.pinsentmasons.com/out-law/news/fca-moves-to-clarify-scope-of-regulation-of-account-information-services-under-psd2)
- Salt Edge offers access to "Partners who do not possess their license, allowing them to use the same APIs as our Clients under their License" — [Salt Edge docs](https://docs.saltedge.com/v6/)
- Mastercard Open Finance Europe (ex-Aiia) has separate "unlicensed" product tracks (Aiia Data / Insights) — [Mastercard developer FAQ](https://developer.mastercard.com/open-finance-europe/documentation/unlicensed/aiia-data/faq/)
- Enable Banking (an AISP licensed by FIN-FSA, Finland): production calls rely on Enable Banking "acting as an authorised AISP". Apps cannot be made public before a contract is signed. Pricing is volume-based (accounts accessed per month), and a "Get a Quote" form was added in March 2026 — [Enable Banking FAQ](https://enablebanking.com/docs/faq); [Terms](https://enablebanking.com/terms); [Changelog March 2026](https://enablebanking.com/blog/2026/04/08/enable-banking-changelogmarch-2026)
- finAPI publishes a price list — [finAPI prices](https://www.finapi.io/en/prices/) (not opened; amounts not verified)

### Inferences
- The "partner under licence" route is the realistic indirect route for an app. The developer does not need its own registration, but needs a commercial contract, which usually requires a legal entity.
- Project context, internal and not externally verified: the project's git history records a reply from Salt Edge saying it works only with companies, with a minimum of €1,000/month and a 3-year term, and that a self-service tier is planned for Q1 2027. This fits the inference that these programmes are not aimed at solo developers.
- Becoming a formal *registered agent* of an AISP is rarely offered to individuals. I found no provider advertising a cheap "agent programme" for natural persons.

### Gaps
- No public price lists from Enable Banking, Tink, GoCardless Bank Account Data (ex-Nordigen, historically free), Yapily or Salt Edge self-service were verified in this session.
- No source on whether any EU aggregator onboards natural persons without a VAT number in 2026.

## 3. eIDAS QWAC/QSealC certificates for direct PSD2 access

### Takeaway
Direct access to bank PSD2 APIs (and CBI Globe) requires eIDAS QWAC + QSealC certificates carrying the PSD2 role and the **authorisation number issued by the national competent authority**. A non-licensed individual therefore cannot obtain them, regardless of price. Prices range from about €135–€450 per certificate per year (Slovakia, Greece) to €1,900 for 2 years at InfoCert (Italy).

### Cited Findings
- InfoCert: PSD2 QWAC and QSealC at **€1,900.00 + VAT for 2 years**. InfoCert partners with CBI to supply QWAC/QSealC to CBI Globe participants — [InfoCert PSD2 Certificates](https://infocert.digital/psd2-suite); [CBI Globe – Certificati eIDAS](https://www.cbiglobe.com/How-to-join/Certificati-eIDAS)
- Disig (Slovakia), price list valid from 11 Nov 2025: QWAC for PSD2 €156.67 (no VAT), QSealC for PSD2 €135.00 (no VAT), each for 365 days — [Disig price list](https://eidas.disig.sk/en/qualified-certificates/pricelist)
- HARICA (Greece): QWAC-PSD2 from €400/year, QSealC-PSD2 from €450/year — [HARICA](https://www.harica.gr/en/posts/post-3211)
- Sectigo: PSD2 QWAC orders require a PSD2 authorisation number from the national competent authority (NCA) — [Sectigo PSD2 QWAC (IT)](https://www.sectigo.com/it/certificati-ssl-tls/psd2-qwac)
- Under the final RTS, third-party providers (TPPs) must identify themselves to banks via eIDAS certificates on the dedicated interface — [Pinsent Masons (older, 2017–2019)](https://www.pinsentmasons.com/out-law/news/psd2-screen-scraping-ban-confirmed-in-finalised-standards)

### Inferences
- The certificate cost is minor compared with the licence, and the licence is the real gate: no NCA number, no PSD2 certificate. Namirial and Aruba prices were not found, but the same constraint applies.

### Gaps
- Namirial, Aruba and Actalis PSD2 certificate prices were not found.

## 4. Is an app that lets users access their OWN data an AIS? Technical-service-provider exclusion, on-device processing

### Takeaway
PSD2 art. 3(j) excludes technical service providers **but expressly carves out AIS and PIS**, so "we're just a tech provider" does not exempt an AIS-like service. If the developer's app or servers connect to the bank and consolidate account data for the user, that is an AIS, whoever owns the data. The EBA says the AIS definition does not even require that the consolidated information be delivered to the user. The legally clean paths for an unlicensed developer are:
- (a) the user connects through a **licensed aggregator**, which is the AISP and holds the contract with the user, and the app only receives data through it;
- (b) the app does **not** access the bank at all and only processes data the user imports, such as CSV/OFX/PDF exports.

A purely on-device client that the user operates against their own bank is a grey area. I found no EBA Q&A clearly exempting it.

### Cited Findings
- Art. 3(j) PSD2 excludes services by technical providers that support payment services without possessing funds, "excluding payment initiation services and account information services" — [PSD2 Art. 3 text (appliedincantations)](https://appliedincantations.com/psd2/article-3/); [lawbster PSD2 Art. 3](https://lawbster.eu/workspace/psd2/article/3&gsessionid=SJdKdR7rmlT3_i_S1GFNtKaxs3TB1Wk0-cf3qbE5qGB8EoA8C6Ks0A)
- Academic analysis: AISPs are covered by the Directive even where they could be seen as technical service providers under art. 3(j) — [Osgoode, Geva (older)](https://digitalcommons.osgoode.yorku.ca/cgi/viewcontent.cgi?article=3718&context=scholarly_works)
- EBA Q&A 2018_4098: arts. 4(16) and 67 PSD2 "do not require that the AISP provides the consolidated information to the PSU" for the service to be an AIS — [EBA Q&A 2018_4098](https://www.eba.europa.eu/single-rule-book-qa/qna/view/publicId/2018_4098)
- AIS is defined as "an online service that provides consolidated information to a payment service user on one or more payment accounts" — [FCA AIS/PIS page](https://www.fca.org.uk/firms/revised-payment-services-directive-psd2/ais-pis)
- In the UK, whether a startup must be an agent or a registered AISP depends on whether its activity falls within "account information services" (older) — [Kemp Little](https://www.kemplittle.com/blog/open-banking-and-the-aisp-agent-views-on-the-fcas-proposed-guidance/)
- EBA Opinion EBA-Op-2018-7: PSPs that outsource access to technical service providers may use multiple certificates. TSPs act *on behalf of a licensed PSP*, not instead of one — [EBA Q&A search results](https://www.eba.europa.eu/single-rule-book-qa/qna/view/publicId/2018_4188)
- In the PSD2 review, industry pressed to narrow art. 3(j) further — [EBF response](https://www.ebf.eu/wp-content/uploads/2022/07/EBF-Response-to-Commission-Consultation-on-PSD2.pdf); [EBA Opinion on PSD2 review 2022](https://www.eba.europa.eu/sites/default/files/document_library/Publications/Opinions/2022/Opinion%20od%20PSD2%20review%20(EBA-Op-2022-06)/1036016/EBA's%20response%20to%20the%20Call%20for%20advice%20on%20the%20review%20of%20PSD2.pdf)

### Inferences
- The key factor is **who provides the "online service" of accessing and consolidating accounts**. If it is a licensed aggregator under its own contract with the user (consent screen, ToS), the app developer is a client or technical recipient and does not need a licence. If it is the developer's own code or servers, the developer is likely doing AIS.
- A user who logs in to their own bank and exports their own data is not receiving an AIS. Importing files the user downloaded is outside PSD2 entirely.
- On-device-only aggregation software (the user's own credentials, no developer servers) is not clearly addressed by EBA/Banca d'Italia. The developer would still be "providing" software that accesses accounts. Treat this as legally uncertain and get a formal opinion (e.g. a Banca d'Italia query) before relying on it.

### Gaps
- No EBA Q&A or Banca d'Italia statement was found that explicitly addresses consumer-operated, on-device aggregation software. This is the central open question for the product.

## 5. Screen scraping after the PSD2 RTS (Sept 2019)

### Takeaway
Since 14 Sept 2019, TPPs may no longer screen-scrape; they must identify themselves via the bank's dedicated interface, with the fallback interface only under strict conditions. PSD3/PSR keeps dedicated APIs as the main channel. The ban targets TPPs, so screen scraping by an unlicensed developer's app on users' behalf is not a safe route.

### Cited Findings
- The Commission confirmed screen scraping would no longer be allowed once the RTS applied, with a narrower fallback under which TPPs must identify themselves (older) — [Pinsent Masons](https://www.pinsentmasons.com/out-law/news/psd2-screen-scraping-ban-confirmed-in-finalised-standards)
- The full ban was due to apply on 14 Sept 2019. The FCA (UK) and the Austrian FMA (Austria) gave temporary extensions (older) — [Pinsent Masons – FCA lifeline](https://www.pinsentmasons.com/out-law/news/psd2-fca-gives-temporary-lifeline-to-screen-scrapers); [FMA](https://www.fma.gv.at/en/fma-grants-temporary-extension-for-psd-ii-interfaces-to-ensure-the-seamless-functioning-of-payment-transactions/)
- Under PSD3/PSR, banks must maintain a dedicated, secure API for AIS/PIS providers, with some exceptions — [openbankingtracker PSD3 guide (snippet)](https://openbankingtracker.com/guides/psd3-psr-readiness); [DLA Piper 2026](https://www.dlapiper.com/en/insights/publications/2026/03/psd3-and-psr)

### Inferences
- For the user themselves, logging in and scraping their own web banking is not regulated as a payment service. But building and distributing an app that does so for users is functionally AIS, or a breach of bank terms of service.
- Background knowledge, not verified in this session: PSD2 art. 69 obliges the user to keep personalised security credentials safe, so sharing them with a non-licensed third party may shift fraud liability to the user.

### Gaps
- No Italian bank ToS clauses on credential sharing or automated access were checked.
- The PSR final text on whether screen scraping is explicitly prohibited was not verified (Council doc ST 8543/1/26 not opened).

## 6. PSD3 / PSR status (2026)

### Takeaway
The package was politically agreed on 27 Nov 2025 and the final compromise texts were published on 23 Apr 2026. The Council adopted its first-reading position on 29 Oct 2026, and the Parliament's second-reading plenary is indicatively set for **14 Dec 2026**. Publication in the Official Journal is expected around the turn of 2026/2027, with application about 21 months later (≈ H2 2028). PSR adds a mandatory **permission dashboard** at banks and bans obstacles to AIS access. It does **not** create a route for unlicensed individuals, and existing PIs/AISPs will need re-authorisation.

### Cited Findings
- Provisional agreement on 27 Nov 2025. Authorised open banking providers must be able to access account data, and prohibited obstacles are listed. Customers get a dashboard to monitor and manage permissions — [European Parliament press release](https://www.europarl.europa.eu/news/en/press-room/20251121IPR31540/payment-services-deal-more-protection-from-online-fraud-and-hidden-fees)
- Final compromise texts published 23 Apr 2026. Indicative application H1 2028 (21 months) — [Clifford Chance Apr 2026](https://www.cliffordchance.com/content/dam/cliffordchance/briefings/2026/04/impact-of-psd3-are-you-ready.pdf); [Mondaq](https://www.mondaq.com/ireland/financial-services/1782218/psd3-and-psr-final-compromise-texts-published)
- ECON approved on 5 May 2026 (PSD3: 55–3–5) — [ClearingPost](https://clearingpost.com/insights/econ-committee-adopts-psd3-psr-may-2026/)
- Council first-reading position adopted on 29 Oct 2026, unanimously. EP second-reading plenary indicatively 14 Dec 2026. Not in the OJ as of Oct 2026. OJ publication expected Dec 2026–Q1 2027. Entry into force 20 days after publication, application 21 months later — [psd3changes.com tracker](https://psd3changes.com/); [Fintech Passport tracker](https://fintechpassport.eu/psd3-and-payment-services-regulation-tracker/); [EP Legislative Train](https://www.europarl.europa.eu/legislative-train/theme-an-economy-that-works-for-people/file-payment-services-and-electronic-money-services-(directive))
- The dashboard must let users monitor, withdraw and re-establish access granted to open banking providers — [PwC Legal client alert Apr 2026](https://legal.pwc.de/content/services/regcore-client-alert/pwc-client-alert-eus-new-payments-framework-april-2026.pdf)
- Existing PIs/EMIs will need re-authorisation under PSD3 — [compliance-support.nl](https://compliance-support.nl/english/knowledge/psd3-psr/); [Dudkowiak](https://www.dudkowiak.com/blog/psd3-and-psr-final-texts-agreed-new-obligations-for-payment-institutions)
- Sources conflict on timing. Older 2026 sources (Clifford Chance, DLA Piper) expected OJ publication in spring/summer 2026, which did not happen.

### Inferences
- PSR makes life easier and cheaper for **licensed** AISPs: better APIs, no obstacles, banks' dashboards. That should lower aggregator costs over time, but not before 2028. Nothing in the reviewed sources makes access free or licence-free for individuals.

### Gaps
- I could not confirm from final text whether PSR forbids banks from charging AISPs; sources mention only fee transparency. The 14 Dec 2026 vote had not yet happened at the research date.

## 7. FiDA (Financial Data Access Regulation) status (2026)

### Takeaway
FiDA is **listed for withdrawal** (Annex III) in the Commission's 2027 work programme, adopted on **4 Nov 2026**. Withdrawal is expected within about 6 months, and no replacement has been announced. A similar withdrawal was reversed at the last minute in 2025, so it is not 100% final. In any case FiDA covered *non-payment-account* data (savings, investments, insurance), not current accounts, and required authorised "FISPs". It would not have helped an unlicensed individual.

### Cited Findings
- FiDA is item 5 of the 18 withdrawals in Annex III of the CWP 2027 (4 Nov 2026). No replacement is announced, and a reversal is still possible — [Open Banking Tracker – State of FIDA 2026 (snippet; page 429)](https://www.openbankingtracker.com/blog/state-of-fida-financial-data-access-regulation)
- MLex (3 Nov 2026): the Commission plans to withdraw FiDA within six months, per the draft 2027 programme — [MLex](https://www.mlex.com/mlex/financial-services/articles/2545816/eu-commission-to-withdraw-financial-data-access-proposal-draft-shows-update-)
- PwC Legal alert on the 2027 work programme refers to the FiDA withdrawal — [PwC Legal](https://legal.pwc.de/content/services/regcore-client-alert/pwc-legal-client-alert-european-commission-publishes-its-2027-work-programme.pdf)
- 2025 precedent: a leaked draft marked FiDA for withdrawal, but the final 2026 programme kept it pending and trilogues resumed — [Freshfields "Risen from the ashes"](https://technologyquotient.freshfields.com/post/102k3at/risen-from-the-ashes-fida-trilogue-set-to-move-forward); [Börsen-Zeitung](https://www.boersen-zeitung.de/banken-finanzen/eu-kommission-haelt-doch-an-neuregelung-von-open-finance-fest); [Linklaters](https://financialregulation.linklaters.com/post/102jzyo/its-complicated-the-eus-on-again-off-again-relationship-with-open-finance)
- The Paypers reports, citing POLITICO, that the Commission "has decided" to withdraw. This is stronger than the other reports — [The Paypers](https://thepaypers.com/fintech/news/european-commission-to-reportedly-cancel-fida-bill)

### Inferences
- Do not count on FiDA for any project roadmap.

### Gaps
- The official CWP 2027 Annex III text was not read directly.

## 8. CBI Globe and Italian bank API gateways — can individuals use them?

### Takeaway
No. CBI Globe, the Italian banks' PSD2 gateway, serves banks and regulated TPPs (AISP/PISP/CISP). Joining requires PSD2 eIDAS certificates, which require an NCA licence number. Its sandbox sits behind a reserved API portal for intermediaries. I found no route for a private person to call the production APIs, even for their own account.

### Cited Findings
- CBI Globe lets intermediaries act as "third party" to reach 100% of Italian current accounts. Materials address AISP/PISP/CISP — [CBI Globe](https://www.cbiglobe.com/CBI-Globe); [CBI Globe brochure](https://www.cbi-org.eu/Engine/RAServeFile.php/f/Documenti/CBIGlobe/CBI_Globe_Brochure_ITA.pdf)
- There is a reserved "API Portal" area with technical docs and a sandbox. Interested intermediaries contact CBI to activate — [CBI Globe – Come funziona](https://www.cbiglobe.com/Come-funziona/L/1)
- Joining involves eIDAS certificates (InfoCert partnership) — [CBI Globe – Certificati eIDAS](https://www.cbiglobe.com/How-to-join/Certificati-eIDAS)
- Under the RTS, TPP access through the dedicated interface requires identification via eIDAS certificates — [Pinsent Masons (older)](https://www.pinsentmasons.com/out-law/news/psd2-screen-scraping-ban-confirmed-in-finalised-standards)

### Inferences
- Production PSD2 APIs need a QWAC/QSealC, which needs a licence, so they are closed to individuals. Sandboxes give only mock data. (Some non-Italian banks have offered personal APIs, but none were identified for Italy.)

### Gaps
- I did not check whether any Italian bank offers a personal (non-PSD2) API or export API for its own customers.

## 9. GDPR implications (on-device vs server)

### Takeaway
If bank data goes through the developer's server or an aggregator account the developer controls, the developer is a **controller** for highly sensitive financial data. That means a privacy policy, a legal basis, a DPA with the aggregator, security measures, possibly a DPIA, and Art. 28/44 transfer rules. If processing happens **only on the user's device** and the developer never receives data, the developer is arguably not a controller for that data. The user's own use falls under the household exemption (Art. 2(2)(c)), which is **narrowly construed**. No 2025–2026 EDPB guidance specifically settles the on-device app case.

### Cited Findings
- The household exemption must be "narrowly construed and … considered on a case-by-case basis" — [EDPB statement on smart glasses, Oct 2026](https://www.edpb.europa.eu/system/files/2026-10/20261310_edpb_statement_smart-glasses_en.pdf); [Irish DPC FAQ](https://dataprotection.ie/en/faqs/general/what-household-exemption)
- Scholarship observes a widening notion of joint controllership and a narrowing household exemption for edge or on-device processing — [Chen, Edwards, Urquhart, McAuley (Nottingham)](https://nottingham-repository.worktribe.com/OutputFile/4518310)
- The WIPO guide for app developers stresses that the same person may hold multiple roles and that device-data processing carries significant risk — [WIPO guide](https://wipo.int/ip-development/en/agenda/docs/wipo-guide-data-protection-mobile-apps.pdf)
- EDPB/COM 2025 consultation on the DMA–GDPR interplay: OS providers are generally separate controllers from app providers — [EDPB 2025](https://www.edpb.europa.eu/system/files/2025-10/joint_com-edpb_gls_interplay_dma_gdpr_for_public_consultation_en.pdf)

### Inferences
- With an aggregator that is the AISP, the usual setup is that the aggregator is controller for the AIS, and the app developer is a separate controller as the recipient of the data. On-device storage minimises GDPR exposure, but any sync (e.g. Supabase backend) brings the developer back into controller obligations for that data.

### Gaps
- No authoritative source found applying GDPR roles to an on-device personal-finance aggregator specifically. EDPB Guidelines 07/2020 (controller/processor) were not read.

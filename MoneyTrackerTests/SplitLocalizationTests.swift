import Foundation
import Testing

@Suite("Split localization (S-80p)")
struct SplitLocalizationTests {
    private static let languages = ["it", "en", "de", "es", "fr", "ja", "zh-Hans"]

    private static let splitStringKeys: [String] = [
        "+%@ da recuperare",
        "di cui %@ da recuperare",
        "Crediti da recuperare",
        "Includi nelle previsioni",
        "Somma i crediti aperti al saldo atteso e a «A conti fatti»",
        "split_form_type",
        "split_type_normal",
        "split_type_recurring",
        "split_type_split",
        "split_locked_type_explanation",
        "split_recurring_not_supported",
        "split_summary_receivable",
        "split_summary_exceeds",
        "split_summary_effective",
        "split_summary_expense_total",
        "split_already_received",
        "split_include_me",
        "split_user_remainder",
        "split_user_not_included",
        "split_user_share_auto",
        "split_people",
        "split_per_person",
        "split_custom_shares",
        "split_customized_for_person",
        "split_customized_badge",
        "split_custom_summary",
        "split_equal_parts",
        "split_recent_names",
        "split_person_placeholder",
        "split_person_avatar",
        "split_error_invalid_quote_detail",
        "split_error_sum_exceeds_detail",
        "split_save",
        "split_save_transaction",
        "split_update_transaction",
        "Modifica movimento",
        "split_duplicate_names",
        "split_error_invalid_quote",
        "split_error_missing_expense",
        "split_error_min_people",
        "split_error_sum_exceeds",
        "split_excess_warning",
        "split_remove_division",
        "split_remove_participant_received",
        "split_save_blocked",
        "split_remove_confirmation",
        "split_remove_confirmation_message",
        "split_keep_reimbursements",
        "split_delete_reimbursements",
        "csv.split_role",
        "csv.personal_share",
        "csv.split_role.expense",
        "csv.split_role.reimbursement",
        "demo.person.marco",
        "demo.person.anna",
        "demo.person.luca",
        "demo.tx.rimborso_cena",
        "demo.tx.rimborso_regalo",
        "Da recuperare",
        "Dettaglio credito",
        "Da sistemare",
        "Saldato",
        "Archiviato",
        "Registra incasso",
        "Promemoria",
        "Segna saldato",
        "Riapri",
        "Sistema",
        "Altri incassi",
        "Ricevuto più del dovuto",
        "Da chi",
        "Senza movimento di denaro (compensato)",
        "Compensato",
        "Crea conto Contanti",
        "Elimina duplicato",
        "Aperto",
        "Chiuso",
        "split_row_your_share",
        "split_received_of",
        "split_of_total",
        "split_row_excess",
        "split_person_to_settle",
        "split_status_open",
        "split_detail_total_expense",
        "split_detail_your_share",
        "split_detail_people_header",
        "split_detail_payments_header",
        "split_detail_swipe_delete",
        "split_detail_no_payments",
        "split_person_owed_received",
        "split_payment_income_row",
        "split_payment_ignored_note",
        "split_payment_excess_badge",
        "split_future_readonly_title",
        "split_future_readonly_message",
        "split_duplicate_message",
        "split_invalid_message",
        "split_share_single_reminder",
        "split_payment_context_subtitle",
        "split_payment_remaining_badge",
        "split_payment_amount_label",
        "split_payment_owed_hint",
        "split_offset_exceeds_remaining",
        "split_payment_excess_warning",
        "split_payment_account_label",
        "split_payment_date_title",
        "split_payment_date_subtitle",
        "split_payment_offset_subtitle",
        "split_payment_cta_with_amount",
        "split_reimbursement_title_format",
        "split_delete_expense_title",
        "split_delete_expense_message",
        "split_delete_reimbursement_title",
        "split_delete_reimbursement_message",
        "split_delete_payment_title",
        "split_delete_offset_message",
        "split_delete_money_payment_message",
        "split_reimbursement_linked_to",
        "split_unlink_reimbursement",
        "Da rimborsare",
        "Segna come da rimborsare",
        "Per persona",
        "Aperti",
        "Saldati",
        "Archiviati",
        "Promemoria crediti aperti",
        "Spento",
        "OK",
        "split_reminder_setting_subtitle",
        "split_reminder_title",
        "split_reminder_body",
        "split_reminder_body_hidden",
        "split_share_multi_reminder",
        "split_share_multi_line",
        "split_people_empty_title",
        "split_people_empty_subtitle",
        "split_people_grouped_header",
        "split_people_unnamed_header",
        "split_people_total_title",
        "split_people_preview_label",
        "split_people_item_subtitle",
        "split_filter_empty_open",
        "split_filter_empty_settled",
        "split_filter_empty_archived",
        "split_filter_empty_subtitle",
        "split_mark_error_title",
        "split_mark_error_message",
    ]

    private static let splitPluralKeys: [String] = [
        "split_open_credits_count",
        "split_reminder_days",
        "split_people_count",
        "split_open_expenses_count",
        "split_people_with_me",
        "split_people_without_me",
        "split_detail_equal_parts",
        "split_detail_custom_parts",
        "split_person_owes_count",
        "split_account_delete_impact",
    ]

    /// Extracts argument slot types in order (1-based) so both `%@ %d` and `%2$@ %1$@`
    /// verify identical count, argument indices, and specifier types across languages.
    private static func placeholderSignature(of text: String) -> [String] {
        let pattern = /%(?:(\d+)\$)?([@dfsu]|ll[du]|l[du])/
        var slots: [Int: String] = [:]
        var nextImplicit = 1
        for match in text.matches(of: pattern) {
            let index: Int
            if let explicit = match.output.1, let parsed = Int(explicit) {
                index = parsed
            } else {
                index = nextImplicit
                nextImplicit += 1
            }
            let type = String(match.output.2)
            slots[index] = type
        }
        return slots.keys.sorted().map { "\($0):\(slots[$0]!)" }
    }

    private static func loadStrings(language: String) throws -> [String: String] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let data = try Data(contentsOf: folder.appending(path: "Localizable.strings"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: String])
    }

    private static func loadStringsDict(language: String) throws -> [String: Any] {
        let folder = try #require(Bundle.main.url(forResource: language, withExtension: "lproj"))
        let data = try Data(contentsOf: folder.appending(path: "Localizable.stringsdict"))
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil)
        return try #require(plist as? [String: Any])
    }

    @Test("Every split string exists, is non-empty, has matching placeholders and no triple dots in all 7 languages")
    func allSplitStringsExistAndMatchPlaceholders() throws {
        let reference = try Self.loadStrings(language: "it")
        for key in Self.splitStringKeys {
            let refValue = try #require(reference[key], "Missing reference Italian key: \(key)")
            #expect(!refValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty it/\(key)")
        }
        // R-02: etichetta breve «Da Rimborsare» al posto di «Segna come da rimborsare»
        #expect(reference["Segna come da rimborsare"] == "Da Rimborsare")

        for lang in Self.languages {
            let strings = try Self.loadStrings(language: lang)
            for key in Self.splitStringKeys {
                let value = try #require(strings[key], "Missing \(lang)/\(key)")
                #expect(!value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(lang)/\(key)")
                #expect(!value.contains("..."), "ASCII ellipsis found in \(lang)/\(key): \(value)")
                let refSig = Self.placeholderSignature(of: reference[key]!)
                let sig = Self.placeholderSignature(of: value)
                #expect(sig == refSig, "Placeholder mismatch in \(lang)/\(key): expected \(refSig), got \(sig)")
            }
            // Ensure pluralized keys were moved out of Localizable.strings
            for pluralKey in Self.splitPluralKeys {
                #expect(strings[pluralKey] == nil, "\(lang)/\(pluralKey) should live only in Localizable.stringsdict")
            }
        }
    }

    @Test("Every split plural exists in Localizable.stringsdict with CLDR categories for all 7 languages")
    func allSplitPluralsExistWithValidCategories() throws {
        for lang in Self.languages {
            let dict = try Self.loadStringsDict(language: lang)
            let expectedCategories: Set<String> = (lang == "ja" || lang == "zh-Hans") ? ["other"] : ["one", "other"]
            for key in Self.splitPluralKeys {
                let entry = try #require(dict[key] as? [String: Any], "Missing stringsdict entry \(lang)/\(key)")
                let formatKey = try #require(entry["NSStringLocalizedFormatKey"] as? String)
                #expect(!formatKey.isEmpty, "Empty format key in \(lang)/\(key)")
                let subDicts = entry.filter { $0.key != "NSStringLocalizedFormatKey" }
                #expect(!subDicts.isEmpty, "No plural variables in \(lang)/\(key)")
                for (varName, rawSpec) in subDicts {
                    let spec = try #require(rawSpec as? [String: String], "Invalid plural spec \(lang)/\(key)/\(varName)")
                    let categories = Set(spec.keys.filter { !$0.hasPrefix("NSString") })
                    #expect(categories == expectedCategories, "Categories mismatch in \(lang)/\(key)/\(varName): \(categories)")
                    for cat in categories {
                        let val = spec[cat] ?? ""
                        #expect(!val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, "Empty \(lang)/\(key)/\(varName)/\(cat)")
                        #expect(!val.contains("..."), "ASCII ellipsis in \(lang)/\(key)/\(varName)/\(cat)")
                    }
                }
            }
        }
    }

    @Test("split_account_delete_impact renders singular and plural correctly for both counts in all 7 languages")
    func accountDeleteImpactDoublePlural() throws {
        let cases: [(String, [(Int, Int, String)])] = [
            ("it", [
                (1, 1, "Contiene 1 spesa divisa e 1 rimborso."),
                (1, 2, "Contiene 1 spesa divisa e 2 rimborsi."),
                (2, 1, "Contiene 2 spese divise e 1 rimborso."),
                (0, 1, "Contiene 0 spese divise e 1 rimborso."),
                (3, 4, "Contiene 3 spese divise e 4 rimborsi."),
            ]),
            ("en", [
                (1, 1, "Contains 1 split expense and 1 reimbursement."),
                (1, 2, "Contains 1 split expense and 2 reimbursements."),
                (2, 1, "Contains 2 split expenses and 1 reimbursement."),
            ]),
            ("de", [
                (1, 1, "Enthält 1 geteilte Ausgabe und 1 Rückzahlung."),
                (1, 2, "Enthält 1 geteilte Ausgabe und 2 Rückzahlungen."),
                (2, 1, "Enthält 2 geteilte Ausgaben und 1 Rückzahlung."),
            ]),
            ("es", [
                (1, 1, "Contiene 1 gasto dividido y 1 reembolso."),
                (1, 2, "Contiene 1 gasto dividido y 2 reembolsos."),
                (2, 1, "Contiene 2 gastos divididos y 1 reembolso."),
            ]),
            ("fr", [
                (1, 1, "Contient 1 dépense partagée et 1 remboursement."),
                (1, 2, "Contient 1 dépense partagée et 2 remboursements."),
                (2, 1, "Contient 2 dépenses partagées et 1 remboursement."),
            ]),
            ("ja", [
                (1, 1, "割り勘支出1件と返金1件が含まれています。"),
                (2, 3, "割り勘支出2件と返金3件が含まれています。"),
            ]),
            ("zh-Hans", [
                (1, 1, "包含 1 笔分摊支出和 1 笔还款。"),
                (2, 3, "包含 2 笔分摊支出和 3 笔还款。"),
            ]),
        ]

        for (lang, expectations) in cases {
            let path = try #require(Bundle.main.path(forResource: lang, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let format = bundle.localizedString(forKey: "split_account_delete_impact", value: nil, table: nil)
            for (splits, reimb, expected) in expectations {
                let rendered = String.localizedStringWithFormat(format, splits, reimb)
                #expect(rendered == expected, "\(lang) (\(splits), \(reimb)): got '\(rendered)', expected '\(expected)'")
            }
        }
    }

    @Test("Newly pluralized split editor and detail strings render singular and plural correctly")
    func editorAndDetailPlurals() throws {
        let cases: [(String, String, Int, String)] = [
            ("it", "split_people_with_me", 1, "Tu + 1 altro partecipante"),
            ("it", "split_people_with_me", 3, "Tu + 3 altri partecipanti"),
            ("it", "split_people_without_me", 1, "1 partecipante"),
            ("it", "split_people_without_me", 2, "2 partecipanti"),
            ("it", "split_detail_equal_parts", 1, "Parti uguali · 1 quota"),
            ("it", "split_detail_equal_parts", 3, "Parti uguali · 3 quote"),
            ("it", "split_detail_custom_parts", 1, "Quote personalizzate · 1 quota"),
            ("it", "split_detail_custom_parts", 4, "Quote personalizzate · 4 quote"),
            ("en", "split_people_with_me", 1, "You + 1 other"),
            ("en", "split_people_with_me", 2, "You + 2 others"),
            ("en", "split_people_without_me", 1, "1 participant"),
            ("en", "split_people_without_me", 3, "3 participants"),
            ("de", "split_people_with_me", 1, "Du + 1 weitere Person"),
            ("de", "split_people_with_me", 2, "Du + 2 weitere Personen"),
            ("de", "split_detail_custom_parts", 1, "Individuell · 1 Anteil"),
            ("de", "split_detail_custom_parts", 3, "Individuell · 3 Anteile"),
            ("fr", "split_people_with_me", 1, "Vous + 1 autre"),
            ("fr", "split_people_with_me", 2, "Vous + 2 autres"),
            ("es", "split_people_with_me", 1, "Tú + 1 persona más"),
            ("es", "split_people_with_me", 2, "Tú + 2 personas más"),
        ]

        for (lang, key, count, expected) in cases {
            let path = try #require(Bundle.main.path(forResource: lang, ofType: "lproj"))
            let bundle = try #require(Bundle(path: path))
            let format = bundle.localizedString(forKey: key, value: nil, table: nil)
            let rendered = String.localizedStringWithFormat(format, count)
            #expect(rendered == expected, "\(lang)/\(key) (\(count)): got '\(rendered)', expected '\(expected)'")
        }
    }
}

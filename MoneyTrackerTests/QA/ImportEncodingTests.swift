import Foundation
import Testing
@testable import MoneyTracker

/// QA-002 (2026-12-10): un CSV salvato da Excel su Windows è in Windows-1252, non in UTF-8:
/// con una «è» o una «à» veniva rifiutato come «file illeggibile». Ora si legge; il JSON resta solo UTF-8.
@Suite("QA · codifiche dei file di importazione")
struct ImportEncodingTests {
    private let csvLines = [
        "Data;Descrizione;Importo;Tipo;Categoria;Conto;Fatto;Ricorrenza",
        "01/12/2026;Caffè e cornetto;12,50;Uscita;Bar;Conto Principale;Sì;",
        "02/12/2026;Stipendio di dicembre;1.850,00;Entrata;Lavoro;Conto Principale;Sì;",
    ]

    private func csvData(_ encoding: String.Encoding, bom: Data = Data()) -> Data {
        bom + csvLines.joined(separator: "\r\n").data(using: encoding)!
    }

    @Test("CSV in UTF-8, con e senza BOM, è letto")
    func utf8WithAndWithoutBOM() throws {
        let plain = try ImportReader.read(data: csvData(.utf8))
        let withBOM = try ImportReader.read(data: csvData(.utf8, bom: Data([0xEF, 0xBB, 0xBF])))
        #expect(plain.transactions.count == 2)
        #expect(withBOM.transactions.count == 2)
    }

    @Test("CSV in Windows-1252 (Excel su Windows) è letto e le lettere accentate restano intatte")
    func windows1252() throws {
        let file = try ImportReader.read(data: csvData(.windowsCP1252))
        #expect(file.transactions.count == 2)
        #expect(file.transactions.first?.name == "Caffè e cornetto")
    }

    @Test("Byte binari con NUL restano illeggibili: nessuna lettura di spazzatura")
    func binaryStaysRejected() {
        #expect(throws: ImportReadError.unreadableEncoding) {
            _ = try ImportReader.read(data: Data([0xFF, 0xFE, 0x00, 0xC0]))
        }
        #expect(throws: ImportReadError.unreadableEncoding) {
            _ = try ImportReader.read(data: Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0x00, 0x00]))   // intestazione PNG
        }
    }

    @Test("Un JSON non UTF-8 non viene reinterpretato")
    func jsonMustBeUTF8() {
        let data = "{\"nome\": \"Caffè\"}".data(using: .windowsCP1252)!
        #expect(throws: ImportReadError.unreadableEncoding) { _ = try ImportReader.read(data: data) }
    }
}

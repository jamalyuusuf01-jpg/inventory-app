import 'package:excel/excel.dart' as xl;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

// Wrap every money value in Amt(...). In the browser a whole number such
// as 6.0 cannot be told apart from the count 6, so money is marked.
class Amt {
  final double v;
  const Amt(this.v);
}

// One table of the report (becomes a sheet in Excel and a table in the PDF)
class ReportTable {
  final String name;
  final List<String> headers;
  final List<List<Object>> rows; // each value: String, int or Amt

  const ReportTable(this.name, this.headers, this.rows);
}

class ReportExport {
  final String title;
  final String period;
  final String generated;
  final String fileName; // without extension
  final List<String> shop; // shop name, address, phone
  final List<List<Object>> summary; // [label, value]
  final List<ReportTable> tables;

  const ReportExport({
    required this.title,
    required this.period,
    required this.generated,
    required this.fileName,
    required this.shop,
    required this.summary,
    required this.tables,
  });
}

String _fmt(Object v) => v is Amt ? v.v.toStringAsFixed(2) : v.toString();

bool _isNumber(Object v) => v is num || v is Amt;

// ============================================================ PDF

Future<void> exportPdf(ReportExport r) async {
  final doc = pw.Document(title: r.title);
  const green = PdfColor.fromInt(0xFF0F8A3C);
  const light = PdfColor.fromInt(0xFFF1F6F2);
  const rowLimit = 300;

  final heading = pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold);
  final muted = pw.TextStyle(fontSize: 9, color: PdfColors.grey600);

  pw.Widget buildTable(List<String> headers, List<List<Object>> rows) {
    final aligns = <int, pw.Alignment>{};
    for (int c = 0; c < headers.length; c++) {
      final numeric = rows.isNotEmpty && _isNumber(rows.first[c]);
      aligns[c] = numeric ? pw.Alignment.centerRight : pw.Alignment.centerLeft;
    }
    return pw.TableHelper.fromTextArray(
      headers: headers,
      data: [
        for (final row in rows) [for (final v in row) _fmt(v)],
      ],
      headerStyle: pw.TextStyle(
        color: PdfColors.white,
        fontWeight: pw.FontWeight.bold,
        fontSize: 9,
      ),
      headerDecoration: const pw.BoxDecoration(color: green),
      cellStyle: const pw.TextStyle(fontSize: 9),
      oddRowDecoration: const pw.BoxDecoration(color: light),
      cellAlignments: aligns,
      headerAlignments: aligns,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 4),
      border: pw.TableBorder.all(color: PdfColors.grey300, width: 0.5),
    );
  }

  doc.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(32),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerRight,
        child: pw.Text('Page ${c.pageNumber} of ${c.pagesCount}', style: muted),
      ),
      build: (c) => <pw.Widget>[
        pw.Container(
          width: double.infinity,
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: green,
            borderRadius: pw.BorderRadius.circular(8),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                r.title,
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 20,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                r.period,
                style: pw.TextStyle(color: PdfColors.white, fontSize: 12),
              ),
              for (final line in r.shop)
                pw.Text(
                  line,
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 10),
                ),
              pw.SizedBox(height: 4),
              pw.Text(
                r.generated,
                style: pw.TextStyle(color: PdfColors.white, fontSize: 9),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 16),
        pw.Text('Summary', style: heading),
        pw.SizedBox(height: 6),
        buildTable(['Item', 'Value'], r.summary),
        for (final t in r.tables) ...[
          pw.SizedBox(height: 18),
          pw.Text(t.name, style: heading),
          pw.SizedBox(height: 6),
          if (t.rows.isEmpty)
            pw.Text('No data for this period', style: muted)
          else
            buildTable(t.headers, t.rows.take(rowLimit).toList()),
          if (t.rows.length > rowLimit)
            pw.Padding(
              padding: const pw.EdgeInsets.only(top: 4),
              child: pw.Text(
                'Showing the first $rowLimit of ${t.rows.length} rows. Download the Excel file for the full list.',
                style: muted,
              ),
            ),
        ],
      ],
    ),
  );

  final bytes = await doc.save();
  await Printing.sharePdf(bytes: bytes, filename: '${r.fileName}.pdf');
}

// ============================================================ EXCEL

xl.CellValue _cell(Object v) {
  if (v is Amt) return xl.DoubleCellValue((v.v * 100).round() / 100);
  if (v is int) return xl.IntCellValue(v);
  if (v is double) return xl.DoubleCellValue(v);
  return xl.TextCellValue(v.toString());
}

// Returns false when the platform cannot download the file yet.
bool exportExcel(ReportExport r) {
  final excel = xl.Excel.createExcel();
  excel.rename('Sheet1', 'Summary');

  final head = xl.CellStyle(
    bold: true,
    fontColorHex: xl.ExcelColor.white,
    backgroundColorHex: xl.ExcelColor.fromHexString('#0F8A3C'),
  );
  final big = xl.CellStyle(bold: true, fontSize: 16);

  void put(xl.Sheet sh, int row, int col, Object v, [xl.CellStyle? style]) {
    final cell = sh.cell(
      xl.CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row),
    );
    cell.value = _cell(v);
    if (style != null) cell.cellStyle = style;
  }

  // ---- Summary sheet
  final s = excel['Summary'];
  int row = 0;
  put(s, row++, 0, r.title, big);
  put(s, row++, 0, r.period);
  for (final line in r.shop) {
    put(s, row++, 0, line);
  }
  put(s, row++, 0, r.generated);
  row++;
  put(s, row, 0, 'Item', head);
  put(s, row++, 1, 'Value', head);
  for (final pair in r.summary) {
    put(s, row, 0, pair[0]);
    put(s, row++, 1, pair[1]);
  }
  s.setColumnWidth(0, 36);
  s.setColumnWidth(1, 18);

  // ---- One sheet per table
  for (final t in r.tables) {
    final sh = excel[t.name];
    for (int c = 0; c < t.headers.length; c++) {
      put(sh, 0, c, t.headers[c], head);
      sh.setColumnWidth(c, c == 0 ? 26 : 16);
    }
    for (int i = 0; i < t.rows.length; i++) {
      for (int c = 0; c < t.rows[i].length; c++) {
        put(sh, i + 1, c, t.rows[i][c]);
      }
    }
  }

  if (kIsWeb) {
    excel.save(fileName: '${r.fileName}.xlsx'); // downloads in the browser
    return true;
  }
  return false;
}

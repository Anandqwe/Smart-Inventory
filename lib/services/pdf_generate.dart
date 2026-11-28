import 'dart:convert';
import 'dart:typed_data';

import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:shared_preferences/shared_preferences.dart';

class PdfHelper {
  // Uses ASCII "Rs. " so the built-in PDF Helvetica font never renders missing-glyph boxes
  static final NumberFormat pdfFormatter = NumberFormat.currency(
    locale: 'en_IN',
    symbol: 'Rs. ',
  );

  static List<Map<String, dynamic>> _parseItems(dynamic rawItems) {
    try {
      final dynamic decoded = rawItems is String
          ? jsonDecode(rawItems)
          : rawItems;
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  static double _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0.0;
  }

  static String _formatDate(dynamic rawDate) {
    if (rawDate == null) return 'N/A';
    final parsed = DateTime.tryParse(rawDate.toString());
    if (parsed != null) {
      return DateFormat('dd-MM-yyyy hh:mm a').format(parsed);
    }
    return rawDate.toString().split('.').first;
  }

  static Future<void> generateAndPrintReceipt(Map<String, dynamic> sale) async {
    final Uint8List pdfBytes = await generateReceiptBytes(sale);
    final String receiptId = sale['id']?.toString() ?? 'NA';

    await Printing.layoutPdf(
      onLayout: (PdfPageFormat format) async => pdfBytes,
      name: 'Receipt_$receiptId.pdf',
    );
  }

  static Future<Uint8List> generateReceiptBytes(
    Map<String, dynamic> sale,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final String company =
        (prefs.getString('company_name') ?? '').trim().isNotEmpty
        ? prefs.getString('company_name')!.trim()
        : 'Smart Billing';
    final String gstin = (prefs.getString('gstin_number') ?? '').trim();

    final List<Map<String, dynamic>> items = _parseItems(sale['items']);
    final String receiptId = sale['id']?.toString() ?? 'N/A';
    final String formattedDate = _formatDate(sale['date']);
    final double totalAmount = _toDouble(sale['total']);

    final pdf = pw.Document();

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.roll80,
        build: (pw.Context context) {
          return pw.Padding(
            padding: const pw.EdgeInsets.all(10),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Center(
                  child: pw.Text(
                    company,
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                      fontSize: 16,
                      fontWeight: pw.FontWeight.bold,
                    ),
                  ),
                ),
                if (gstin.isNotEmpty)
                  pw.Center(
                    child: pw.Text(
                      'GSTIN: $gstin',
                      style: const pw.TextStyle(fontSize: 9),
                    ),
                  ),
                pw.Center(
                  child: pw.Text(
                    'Receipt No: #$receiptId',
                    style: const pw.TextStyle(fontSize: 9),
                  ),
                ),
                pw.Center(
                  child: pw.Text(
                    'Date: $formattedDate',
                    style: const pw.TextStyle(fontSize: 8),
                  ),
                ),
                pw.Divider(thickness: 1),
                pw.Table(
                  columnWidths: const {
                    0: pw.FlexColumnWidth(3),
                    1: pw.FlexColumnWidth(1),
                    2: pw.FlexColumnWidth(1.6),
                    3: pw.FlexColumnWidth(1.8),
                  },
                  children: [
                    pw.TableRow(
                      children: [
                        pw.Text(
                          'Item',
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                        pw.Text(
                          'Qty',
                          textAlign: pw.TextAlign.center,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                        pw.Text(
                          'Price',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                        pw.Text(
                          'Total',
                          textAlign: pw.TextAlign.right,
                          style: pw.TextStyle(
                            fontWeight: pw.FontWeight.bold,
                            fontSize: 9,
                          ),
                        ),
                      ],
                    ),
                    pw.TableRow(
                      children: [
                        pw.SizedBox(height: 4),
                        pw.SizedBox(),
                        pw.SizedBox(),
                        pw.SizedBox(),
                      ],
                    ),
                    ...items.map((item) {
                      final String name =
                          item['name']?.toString() ?? 'Unknown Item';
                      final double qty = _toDouble(item['qty']);
                      final double price = _toDouble(item['price']);
                      final double lineTotal = qty * price;
                      final String qtyText = qty % 1 == 0
                          ? qty.toInt().toString()
                          : qty.toStringAsFixed(2);

                      return pw.TableRow(
                        children: [
                          pw.Padding(
                            padding: const pw.EdgeInsets.only(
                              bottom: 2,
                              right: 4,
                            ),
                            child: pw.Text(
                              name,
                              style: const pw.TextStyle(fontSize: 8.5),
                            ),
                          ),
                          pw.Text(
                            qtyText,
                            textAlign: pw.TextAlign.center,
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                          pw.Text(
                            price.toStringAsFixed(2),
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                          pw.Text(
                            lineTotal.toStringAsFixed(2),
                            textAlign: pw.TextAlign.right,
                            style: const pw.TextStyle(fontSize: 8.5),
                          ),
                        ],
                      );
                    }),
                  ],
                ),
                pw.Divider(thickness: 1),
                pw.Row(
                  mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                  children: [
                    pw.Text(
                      'TOTAL',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                    pw.Text(
                      '${pdfFormatter.format(totalAmount)}/-',
                      style: pw.TextStyle(
                        fontWeight: pw.FontWeight.bold,
                        fontSize: 10,
                      ),
                    ),
                  ],
                ),
                pw.SizedBox(height: 16),
                pw.Center(
                  child: pw.Text(
                    'Thank you for your business!',
                    style: pw.TextStyle(
                      fontSize: 7.5,
                      fontStyle: pw.FontStyle.italic,
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );

    return pdf.save();
  }
}

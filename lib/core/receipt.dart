import 'dart:io';

import 'package:intl/intl.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models.dart';
import 'money.dart';

/// Genera el ticket PDF de una venta y lo guarda en Documentos.
///
/// Devuelve la ruta del archivo generado. La carpeta de tickets se crea en
/// `Documentos/Punto de Venta/tickets`. En pruebas se puede pasar una carpeta
/// explícita con [ticketsDir].
Future<String> saveSaleTicket(
  Sale sale, {
  Directory? ticketsDir,
  BusinessSettings? settings,
}) async {
  final business = settings ?? const BusinessSettings();
  final target =
      ticketsDir ??
      Directory(
        p.join(
          (await getApplicationDocumentsDirectory()).path,
          'Punto de Venta',
          'tickets',
        ),
      );
  await target.create(recursive: true);

  final pdf = pw.Document();
  final date = DateFormat('dd/MM/yyyy');
  final time = DateFormat('HH:mm:ss');
  final local = sale.createdAt.toLocal();

  final styleTitulo = pw.TextStyle(
    fontWeight: pw.FontWeight.bold,
    fontSize: 15,
  );
  final stylePequeno = pw.TextStyle(fontSize: 11);

  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.roll80,
      margin: const pw.EdgeInsets.fromLTRB(8, 10, 8, 10),
      build: (context) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Center(child: pw.Text(business.businessName, style: styleTitulo)),
          for (final detail in [
            business.address,
            business.phone,
            business.email,
            business.taxId,
          ])
            if (detail.trim().isNotEmpty)
              pw.Center(child: pw.Text(detail, style: stylePequeno)),
          pw.Center(
            child: pw.Text('Ticket #${sale.id ?? ''}', style: stylePequeno),
          ),
          pw.Center(
            child: pw.Text(
              '${date.format(local)}  ${time.format(local)}',
              style: stylePequeno,
            ),
          ),
          pw.Divider(height: 12),
          for (final item in sale.items)
            pw.Padding(
              padding: const pw.EdgeInsets.only(bottom: 4),
              child: pw.Row(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Expanded(
                    child: pw.Text(
                      '${item.quantity} × ${item.name}',
                      maxLines: 2,
                      overflow: pw.TextOverflow.clip,
                      style: stylePequeno,
                    ),
                  ),
                  pw.SizedBox(width: 8),
                  pw.Text(
                    formatCents(item.lineTotalCents, settings: business),
                    style: stylePequeno,
                  ),
                ],
              ),
            ),
          pw.Divider(height: 12),
          if (sale.taxCents > 0) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Subtotal', style: stylePequeno),
                pw.Text(
                  formatCents(sale.subtotalCents, settings: business),
                  style: stylePequeno,
                ),
              ],
            ),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Impuesto', style: stylePequeno),
                pw.Text(
                  formatCents(sale.taxCents, settings: business),
                  style: stylePequeno,
                ),
              ],
            ),
            pw.SizedBox(height: 4),
          ],
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('TOTAL', style: _bold),
              pw.Text(
                formatCents(sale.totalCents, settings: business),
                style: _bold,
              ),
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text('Forma de pago', style: stylePequeno),
              pw.Text(sale.paymentMethod.label, style: stylePequeno),
            ],
          ),
          if ((sale.paymentReference ?? '').trim().isNotEmpty)
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Referencia', style: stylePequeno),
                pw.Text(sale.paymentReference!.trim(), style: stylePequeno),
              ],
            ),
          if (sale.paymentMethod == PaymentMethod.cash) ...[
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Recibido', style: stylePequeno),
                pw.Text(
                  formatCents(sale.paidCents, settings: business),
                  style: stylePequeno,
                ),
              ],
            ),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Text('Cambio', style: stylePequeno),
                pw.Text(
                  formatCents(sale.changeCents, settings: business),
                  style: stylePequeno,
                ),
              ],
            ),
          ],
          pw.SizedBox(height: 12),
          pw.Center(child: pw.Text(business.ticketFooter, style: stylePequeno)),
        ],
      ),
    ),
  );

  final bytes = await pdf.save();
  final stamp = DateFormat('yyyyMMdd_HHmmss').format(local);
  final base = p.join(target.path, 'ticket_${sale.id ?? 0}_$stamp.pdf');
  var filePath = base;
  var counter = 1;
  while (File(filePath).existsSync()) {
    filePath = p.join(
      target.path,
      'ticket_${sale.id ?? 0}_${stamp}_$counter.pdf',
    );
    counter++;
  }
  await File(filePath).writeAsBytes(bytes);
  return filePath;
}

final _bold = pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 12);

/// Abre el ticket con el visor de PDF predeterminado de Windows.
Future<void> openTicket(String path) async {
  await Process.run('explorer.exe', [path]);
}

import 'dashboard/encabezado_tag_ok.dart';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:intl/intl.dart';
import 'package:file_picker/file_picker.dart';
import 'package:image_picker/image_picker.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:excel/excel.dart' hide Border, TextSpan;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../data/models/trip_history.dart';
import '../data/models/vehiculo_model.dart';
import '../data/services/vehiculo_service.dart';
import '../utils/vehiculo_de_viaje.dart';
import 'auditoria_selector_vehiculo.dart';
import '../data/services/history_service.dart';
import '../data/demo_data.dart';
import '../features/registro_inteligente/openai_extraction_service.dart';
import 'package:tag_ok/utils/file_saver.dart';
import 'package:tag_ok/theme/app_colors.dart';
import 'package:tag_ok/theme/app_estilos.dart';

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key});

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  final HistoryService _historyService = HistoryService();

  // Subpestaña activa (0: Consumo e Historial, 1: Auditoría de Boletas)
  int _activeSubTab = 0;
  bool _isExtracting = false;
  bool _useAI = true;

  // Auditoría de boletas en dos pasos: 1) subir la boleta (archivo o foto);
  // 2) elegir el período y el vehículo, y comparar.
  int _pasoBoleta = 1;
  String? _boletaNombre;
  Uint8List? _boletaBytes;
  bool _boletaEsImagen = false;
  DateTime? _boletaDesde;
  DateTime? _boletaHasta;

  // Variables de Filtro (Subpestaña 1)
  // Vehículo elegido en el filtro de patentes. Siempre hay uno elegido (no
  // existe "Todos"); null solo mientras no hay vehículos registrados.
  String? _selectedPatente;
  String _selectedHighway = 'Todas';
  String _selectedDatePreset =
      'Todos'; // 'Todos', 'Hoy', 'Últimos 7 días', 'Este Mes', 'Personalizado'
  DateTimeRange? _customDateRange;


  // Clasificación de Autopistas de Santiago
  String _classifyHighway(String tollName) {
    final name = tollName.toLowerCase();

    // 0. Rutas de conexión genéricas
    if (name.contains('autopista de conexión') || name.contains('conexión')) {
      return 'Autopista de Conexión';
    }

    // 1. Autopista Central (PA y Ruta 5)
    if (name.startsWith('pa') ||
        name.contains('autopista central') ||
        name.contains('ruta 5')) {
      return 'Autopista Central';
    }

    // 2. Costanera Norte
    if (name.contains('costanera') ||
        name.contains('vivaceta') ||
        name.contains('lo saldes') ||
        name.contains('la dehesa') ||
        name.contains('estoril') ||
        name.contains('padre arteaga') ||
        name.contains('tranqueras') ||
        name.contains('carrascal') ||
        name.contains('padre hurtado') ||
        name.startsWith('ev ') ||
        name.startsWith('sv ')) {
      return 'Costanera Norte';
    }

    // 3. Vespucio Oriente (AVO / Kennedy)
    if (name.contains('avo') ||
        name.contains('kennedy') ||
        name.contains('p101') ||
        name.contains('p102') ||
        name.contains('vespucio oriente')) {
      return 'Vespucio Oriente (AVO)';
    }

    // 4. Vespucio Norte
    if (name.contains('vespucio norte') ||
        name.contains('guanaco') ||
        name.contains('el salto') ||
        name.contains('lo boza') ||
        name.contains('recabal') ||
        name.contains('enea') ||
        name.contains('p14') ||
        name.contains('p13') ||
        name.contains('p12') ||
        name.contains('p15')) {
      return 'Vespucio Norte';
    }

    // 5. Vespucio Sur
    if (name.contains('vespucio sur') ||
        name.contains('pvs') ||
        name.contains('velásquez') ||
        name.contains('velasquez') ||
        name.contains('gran avenida') ||
        name.contains('santa rosa') ||
        name.contains('vicuña mackenna') ||
        name.contains('alderete') ||
        name.contains('2a transversal') ||
        name.contains('los mares') ||
        name.contains('coronel') ||
        name.contains('camino a melipilla') ||
        RegExp(r'^p[1-4]\.[0-9]').hasMatch(name) ||
        RegExp(r'^p17').hasMatch(name)) {
      return 'Vespucio Sur';
    }

    // 6. Rutas de conexión o interurbanas
    if (name.contains('ruta 68')) {
      return 'Ruta 68';
    }
    if (name.contains('ruta 78') || name.contains('autopista del sol')) {
      return 'Ruta 78';
    }

    // Clasificación secundaria inteligente para IDs de pórticos genéricos
    if (name.startsWith('p')) {
      final match = RegExp(r'^p([0-9]+)').firstMatch(name);
      if (match != null) {
        final numVal = int.tryParse(match.group(1) ?? '');
        if (numVal != null) {
          if (numVal >= 10 && numVal <= 16) return 'Vespucio Norte';
          if (numVal >= 1 && numVal <= 9) return 'Vespucio Sur';
        }
      }
    }

    return 'Autopista de Conexión';
  }

  String _formatSpanishDate(String dateStr) {
    try {
      final date = DateTime.parse(dateStr);
      final weekdays = [
        'Lunes',
        'Martes',
        'Miércoles',
        'Jueves',
        'Viernes',
        'Sábado',
        'Domingo',
      ];
      final months = [
        'Enero',
        'Febrero',
        'Marzo',
        'Abril',
        'Mayo',
        'Junio',
        'Julio',
        'Agosto',
        'Septiembre',
        'Octubre',
        'Noviembre',
        'Diciembre',
      ];

      final weekday = weekdays[date.weekday - 1];
      final day = date.day;
      final month = months[date.month - 1];
      final year = date.year;

      return '$weekday, $day de $month de $year';
    } catch (e) {
      return dateStr;
    }
  }

  // Comprueba si un viaje cumple con los filtros activos
  bool _shouldKeepTrip(TripHistory trip) {
    if (_selectedPatente != null &&
        !viajeEsDeVehiculo(trip.vehicleName, _selectedPatente!)) {
      return false;
    }

    final now = DateTime.now();
    DateTime? start;
    DateTime? end;

    if (_selectedDatePreset == 'Hoy') {
      start = DateTime(now.year, now.month, now.day);
      end = DateTime(now.year, now.month, now.day, 23, 59, 59, 999);
    } else if (_selectedDatePreset == 'Últimos 7 días') {
      start = now.subtract(const Duration(days: 7));
      end = now;
    } else if (_selectedDatePreset == 'Este Mes') {
      start = DateTime(now.year, now.month, 1);
      end = now;
    } else if (_selectedDatePreset == 'Personalizado' &&
        _customDateRange != null) {
      start = _customDateRange!.start;
      end = DateTime(
        _customDateRange!.end.year,
        _customDateRange!.end.month,
        _customDateRange!.end.day,
        23,
        59,
        59,
        999,
      );
    }

    if (start != null && end != null) {
      if (trip.date.isBefore(start) || trip.date.isAfter(end)) {
        return false;
      }
    }

    if (_selectedHighway != 'Todas') {
      final hasTollInHighway = trip.tolls.any(
        (toll) => _classifyHighway(toll.name) == _selectedHighway,
      );
      if (!hasTollInHighway) {
        return false;
      }
    }

    return true;
  }

  void _clearAllFilters() {
    setState(() {
      _selectedHighway = 'Todas';
      _selectedDatePreset = 'Todos';
      _customDateRange = null;
    });
  }

  // --- STREAMS Y ACCIONES FIRESTORE ---

  Stream<List<Map<String, dynamic>>> _getAuditedInvoices() {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    return FirebaseFirestore.instance
        .collection('usuarios')
        .doc(userId)
        .collection('audited_invoices')
        .orderBy('uploadDate', descending: true)
        .snapshots()
        .map((snapshot) {
          return snapshot.docs.map((doc) {
            final data = doc.data();
            data['id'] = doc.id;
            return data;
          }).toList();
        });
  }

  Future<void> _deleteAuditedInvoice(String docId) async {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    await FirebaseFirestore.instance
        .collection('usuarios')
        .doc(userId)
        .collection('audited_invoices')
        .doc(docId)
        .delete();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Auditoría eliminada del historial')),
      );
    }
  }

  // --- GENERADOR DEMO JHGK50 (SEED DATABASE) ---

  Future<void> _generateDemoTrips() async {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    final firestore = FirebaseFirestore.instance;
    final tripsCollection = firestore
        .collection('usuarios')
        .doc(userId)
        .collection('trips');

    setState(() => _isExtracting = true);

    try {
      // 1. Borrar viajes demo anteriores de JHGK50 en un batch
      final query = await tripsCollection
          .where('vehicleName', isEqualTo: 'Hyundai (JHGK50)')
          .get();
      if (query.docs.isNotEmpty) {
        final deleteBatch = firestore.batch();
        for (var doc in query.docs) {
          deleteBatch.delete(doc.reference);
        }
        await deleteBatch.commit();
      }

      // 2. Insertar todos los viajes estáticos de prueba (40 viajes, 239 peajes) en un batch
      final insertBatch = firestore.batch();
      for (var trip in staticDemoTrips) {
        final docRef = tripsCollection.doc();
        insertBatch.set(docRef, {
          'date': trip['date'],
          'totalCost': (trip['totalCost'] as num).toDouble(),
          'distanceKm': (trip['distanceKm'] as num).toDouble(),
          'duration': trip['duration'],
          'vehicleName': trip['vehicleName'],
          'tolls': (trip['tolls'] as List)
              .map(
                (t) => {
                  'name': t['name'],
                  'cost': (t['cost'] as num).toDouble(),
                  'timestamp': t['timestamp'],
                },
              )
              .toList(),
        });
      }
      await insertBatch.commit();

      setState(() => _isExtracting = false);

      int totalTollsCount = staticDemoTrips.fold(
        0,
        (acc, trip) => acc + (trip['tolls'] as List).length,
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              '¡Historial demo de la patente JHGK50 (${staticDemoTrips.length} viajes, $totalTollsCount peajes) cargado con éxito!',
            ),
            backgroundColor: AppColors.exito,
          ),
        );
      }
    } catch (e) {
      setState(() => _isExtracting = false);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al sembrar viajes demo: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  Widget _buildFormattedReport(String text) {
    final lines = text.split('\n');
    List<Widget> children = [];

    for (var line in lines) {
      String trimmed = line.trim();
      if (trimmed.isEmpty) {
        children.add(const SizedBox(height: 4));
        continue;
      }

      // Detectar encabezado
      bool isHeader = false;
      if (trimmed.startsWith('### ')) {
        isHeader = true;
        trimmed = trimmed.substring(4).trim();
      }

      // Detectar viñetas
      bool isBullet = false;
      if (trimmed.startsWith('* ') || trimmed.startsWith('- ')) {
        isBullet = true;
        trimmed = trimmed.substring(2).trim();
      }

      // Procesar texto en negrita inline con **
      final List<TextSpan> spans = [];
      final RegExp regExp = RegExp(r'\*\*(.*?)\*\*');
      int lastIndex = 0;

      for (final Match match in regExp.allMatches(trimmed)) {
        if (match.start > lastIndex) {
          spans.add(TextSpan(text: trimmed.substring(lastIndex, match.start)));
        }
        spans.add(
          TextSpan(
            text: match.group(1),
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: AppColors.texto,
            ),
          ),
        );
        lastIndex = match.end;
      }

      if (lastIndex < trimmed.length) {
        spans.add(TextSpan(text: trimmed.substring(lastIndex)));
      }

      Widget lineWidget = RichText(
        text: TextSpan(
          style: TextStyle(
            color: isHeader ? AppColors.primario : AppColors.textoSecundario,
            fontSize: isHeader ? 12 : 11,
            fontWeight: isHeader ? FontWeight.bold : FontWeight.normal,
            height: 1.4,
            fontFamily: 'Roboto',
          ),
          children: spans,
        ),
      );

      if (isBullet) {
        children.add(
          Padding(
            padding: const EdgeInsets.only(left: 4.0, bottom: 6.0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: TextStyle(color: AppColors.primario, fontSize: 12),
                ),
                Expanded(child: lineWidget),
              ],
            ),
          ),
        );
      } else {
        children.add(
          Padding(
            padding: EdgeInsets.only(
              bottom: isHeader ? 8.0 : 4.0,
              top: isHeader ? 6.0 : 0.0,
            ),
            child: lineWidget,
          ),
        );
      }
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: children,
    );
  }

  // --- ALGORITMO DE AUDITORÍA PDF / CSV ---

  bool _checkPorticoMatch(String dbName, String billPortico) {
    final dbLower = dbName.toLowerCase();
    final billLower = billPortico.toLowerCase();

    final cleanDb = dbLower.replaceAll(RegExp(r'[^a-z0-9]'), '');
    final cleanBill = billLower.replaceAll(RegExp(r'[^a-z0-9]'), '');

    if (cleanDb.contains(cleanBill) || cleanBill.contains(cleanDb)) {
      // Evitar falsos positivos en números de pórtico simples de Vespucio Norte (ej: "1" vs "12" o "17")
      final billDigits = RegExp(
        r'^\d+$',
      ).firstMatch(billLower.trim())?.group(0);
      if (billDigits != null) {
        final dbPortNum = RegExp(r'p(\d+)\b').firstMatch(dbLower)?.group(1);
        if (dbPortNum != null) {
          return dbPortNum == billDigits;
        }
      }
      return true;
    }
    return false;
  }

  Future<void> _createGpsTripsForCrossings(
    List<Map<String, dynamic>> crossings,
    String patent,
    bool withDiscrepancies,
    String concessionaire,
  ) async {
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    final firestore = FirebaseFirestore.instance;
    final tripsCollection = firestore
        .collection('usuarios')
        .doc(userId)
        .collection('trips');

    // 1. Borrar viajes anteriores de esta patente en un batch
    final query = await tripsCollection
        .where('vehicleName', isEqualTo: 'Hyundai ($patent)')
        .get();
    if (query.docs.isNotEmpty) {
      final deleteBatch = firestore.batch();
      for (var doc in query.docs) {
        deleteBatch.delete(doc.reference);
      }
      await deleteBatch.commit();
    }

    // Filtrar cruces si es con discrepancias (omitir 1 de cada 8 cruces para probar el sistema de alertas)
    final List<Map<String, dynamic>> crossingsToSimulate = [];
    for (int i = 0; i < crossings.length; i++) {
      if (withDiscrepancies && (i % 8 == 0)) {
        continue;
      }
      crossingsToSimulate.add(crossings[i]);
    }

    // Agrupar cruces por fecha
    final Map<String, List<Map<String, dynamic>>> grouped = {};
    for (var c in crossingsToSimulate) {
      final date = c['date'];
      grouped.putIfAbsent(date, () => []).add(c);
    }

    final List<Map<String, dynamic>> tripsToInsert = [];

    for (var dateStr in grouped.keys) {
      final list = grouped[dateStr]!;
      list.sort((a, b) => a['time'].compareTo(b['time']));

      List<Map<String, dynamic>> currentTolls = [];
      DateTime? firstTime;

      for (var c in list) {
        final cTime = DateTime.parse('${c['date']} ${c['time']}');
        if (firstTime == null) {
          firstTime = cTime;
          currentTolls.add({
            'name': '${c['portico']} - $concessionaire',
            'cost': c['cost'],
            'timestamp': cTime.toIso8601String(),
          });
        } else {
          final diff = cTime.difference(firstTime).inMinutes.abs();
          if (diff <= 120) {
            currentTolls.add({
              'name': '${c['portico']} - $concessionaire',
              'cost': c['cost'],
              'timestamp': cTime.toIso8601String(),
            });
          } else {
            final totalCost = currentTolls.fold(
              0.0,
              (acc, t) => acc + (t['cost'] as double),
            );
            tripsToInsert.add({
              'date': firstTime.toIso8601String(),
              'totalCost': totalCost,
              'distanceKm': currentTolls.length * 4.5,
              'duration': '${currentTolls.length * 5} min',
              'vehicleName': 'Hyundai ($patent)',
              'tolls': List.from(currentTolls),
            });

            firstTime = cTime;
            currentTolls = [
              {
                'name': '${c['portico']} - $concessionaire',
                'cost': c['cost'],
                'timestamp': cTime.toIso8601String(),
              },
            ];
          }
        }
      }

      if (currentTolls.isNotEmpty && firstTime != null) {
        final totalCost = currentTolls.fold(
          0.0,
          (acc, t) => acc + (t['cost'] as double),
        );
        tripsToInsert.add({
          'date': firstTime.toIso8601String(),
          'totalCost': totalCost,
          'distanceKm': currentTolls.length * 4.5,
          'duration': '${currentTolls.length * 5} min',
          'vehicleName': 'Hyundai ($patent)',
          'tolls': List.from(currentTolls),
        });
      }
    }

    // 2. Insertar todos los viajes en un batch
    if (tripsToInsert.isNotEmpty) {
      final insertBatch = firestore.batch();
      for (var tripData in tripsToInsert) {
        final docRef = tripsCollection.doc();
        insertBatch.set(docRef, tripData);
      }
      await insertBatch.commit();
    }
  }

  Map<String, dynamic> _cleanAndDecodeJson(String text) {
    String clean = text.trim();
    if (clean.contains('```')) {
      clean = clean.replaceAll(RegExp(r'^```(json)?', multiLine: true), '');
      clean = clean.replaceAll(RegExp(r'```$', multiLine: true), '');
      clean = clean.trim();
    }
    final firstBrace = clean.indexOf('{');
    final lastBrace = clean.lastIndexOf('}');
    if (firstBrace != -1 && lastBrace != -1 && lastBrace >= firstBrace) {
      clean = clean.substring(firstBrace, lastBrace + 1);
    }
    return jsonDecode(clean) as Map<String, dynamic>;
  }

  String _normalizeInvoiceDate(String rawDate) {
    final clean = rawDate.trim().split(RegExp(r'\s+')).first;
    final separator = clean.contains('/')
        ? '/'
        : (clean.contains('-') ? '-' : '');
    if (separator.isEmpty) {
      throw FormatException('Invalid date format $rawDate');
    }

    final parts = clean.split(separator);
    if (parts.length != 3) {
      throw FormatException('Invalid date format $rawDate');
    }

    if (parts[0].length == 4) {
      return '${parts[0].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[2].padLeft(2, '0')}';
    }

    return '${parts[2].padLeft(4, '0')}-${parts[1].padLeft(2, '0')}-${parts[0].padLeft(2, '0')}';
  }

  String _normalizeInvoiceTime(String rawTime) {
    final clean = rawTime.trim();
    if (clean.isEmpty) return '00:00:00';

    final match = RegExp(r'(\d{1,2}):(\d{2})(?::(\d{2}))?').firstMatch(clean);
    if (match == null) {
      throw FormatException('Invalid time format $rawTime');
    }

    final hour = match.group(1)!.padLeft(2, '0');
    final minute = match.group(2)!;
    final second = (match.group(3) ?? '00').padLeft(2, '0');
    return '$hour:$minute:$second';
  }

  double _parseInvoiceAmount(dynamic rawAmount) {
    if (rawAmount is num) return rawAmount.toDouble();

    String clean = rawAmount.toString().trim();
    clean = clean.replaceAll(RegExp(r'[^\d,.\-]'), '');

    if (clean.contains(',') && clean.contains('.')) {
      clean = clean.replaceAll('.', '').replaceAll(',', '.');
    } else if (clean.contains(',')) {
      clean = clean.replaceAll(',', '.');
    }

    return double.parse(clean);
  }

  Map<String, dynamic> _normalizeCrossing(Map<String, dynamic> crossing) {
    return {
      'date': _normalizeInvoiceDate(crossing['date']?.toString() ?? ''),
      'time': _normalizeInvoiceTime(crossing['time']?.toString() ?? ''),
      'portico': (crossing['portico'] ?? 'Sin pórtico').toString().trim(),
      'cost': _parseInvoiceAmount(crossing['cost']),
    };
  }

  final OpenAiExtractionService _ia = OpenAiExtractionService();

  /// Envía [prompt] a OpenAI (cascada de modelos y reintentos incluidos) y
  /// devuelve el texto JSON de la respuesta.
  Future<String> _generateContentWithFallback(
    String prompt, {
    EvidenciaArchivo? adjunto,
  }) {
    return _ia.generarJsonConFallback(
      partes: [EvidenciaTexto(prompt), ?adjunto],
      nombreEsquema: 'auditoria',
    );
  }

  /// Extrae los cobros de la boleta con IA. Recibe el texto del archivo o,
  /// si la boleta es una fotografía, la imagen en [imagen] (y [rawText] vacío).
  Future<Map<String, dynamic>> _extractDataWithAi(
    String rawText,
    String fileName, {
    EvidenciaArchivo? imagen,
  }) async {
    final limitedText = rawText.length > 60000
        ? rawText.substring(0, 60000)
        : rawText;

    final origen = imagen != null
        ? 'A continuación te proporcionaré una fotografía del documento ("$fileName"). Lee todo el texto visible en la imagen.'
        : 'A continuación te proporcionaré el texto extraído de un archivo llamado "$fileName".';
    final textoDelArchivo = imagen != null
        ? ''
        : '''
Texto del archivo:
"""
$limitedText
"""
''';

    final prompt =
        '''
Eres un asistente experto en analizar comprobantes de pago de TAG, boletas y facturas de autopistas de Chile (ej: Unired, Servipag, Autopista Central, Vespucio Sur, Vespucio Norte, Costanera Norte, etc.).
$origen

Tu tarea es analizar el documento y extraer:
1. La concesionaria principal o emisor (ej: Unired, Autopista Central, Vespucio Sur, etc.). Si no estás seguro, usa "Autopista Desconocida".
2. La patente o RUT/Identificador del cliente o vehículo (ej: AB1234 o 20.904.281-9).
3. La lista de cobros o cuentas pagadas ("crossings"):
   - Si el archivo contiene el detalle de tránsitos por pórticos individuales, extrae cada tránsito (pórtico, fecha en formato "YYYY-MM-DD", hora "HH:MM:SS" o "00:00:00", y costo numérico).
   - Si el archivo es un comprobante de pago o resumen de cuenta pagada por autopista (como Unired, Servipag, Sencillito o factura global), genera una entrada en "crossings" por cada empresa/autopista pagada (usa el nombre de la autopista como "portico", la fecha del comprobante en formato "YYYY-MM-DD" como "date", "00:00:00" como "time", y el monto numérico entero o decimal sin puntos de miles ni símbolos de peso como "cost").

$textoDelArchivo
Debes devolver EXCLUSIVAMENTE un objeto JSON válido con esta estructura estricta:
{
  "concessionaire": "Nombre del Emisor o Autopista",
  "patent": "ABCD12 o RUT",
  "crossings": [
    {
      "date": "2026-08-31",
      "time": "17:24:00",
      "portico": "Nombre de Pórtico o Autopista Pagada",
      "cost": 9053.0
    }
  ]
}
''';

    final responseText = (await _generateContentWithFallback(
      prompt,
      adjunto: imagen,
    )).trim();

    try {
      final parsed = _cleanAndDecodeJson(responseText);
      if (parsed['crossings'] == null ||
          (parsed['crossings'] as List).isEmpty) {
        throw Exception('La IA no encontró cruces legibles en el archivo.');
      }
      return parsed;
    } catch (e) {
      debugPrint('AI Extraction Error: $e\nResponse: $responseText');
      final msg = e.toString().replaceAll('Exception: ', '');
      throw Exception('IA: $msg');
    }
  }

  Future<void> _runAiAudit({
    required List<Map<String, dynamic>> extractedCrossings,
    required List<TripHistory> trips,
    required String patent,
    required String concessionaire,
  }) async {
    // 1. EJECUCIÓN LOCAL PREVIA (DETERMINISTIC PASS)
    // Ordenar cruces extraídos cronológicamente por fecha y hora antes de conciliar
    extractedCrossings.sort((a, b) {
      final dateCompare = a['date'].compareTo(b['date']);
      if (dateCompare != 0) return dateCompare;
      return a['time'].compareTo(b['time']);
    });

    final String targetPatentClean = patent
        .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
        .toUpperCase();

    List<Map<String, dynamic>> auditedDetails = [];
    double totalBilled = 0.0;
    double totalMatched = 0.0;
    List<Map<String, dynamic>> discrepancies = [];

    for (var crossing in extractedCrossings) {
      final String cDateStr = crossing['date'];
      final String cTimeStr = crossing['time'];
      final String cPortico = crossing['portico'];
      final double cCost = crossing['cost'];

      totalBilled += cCost;

      final cDateTime = DateTime.parse('$cDateStr $cTimeStr');
      bool isMatched = false;

      for (var trip in trips) {
        final tripDateStr = DateFormat('yyyy-MM-dd').format(trip.date);
        if (tripDateStr == cDateStr) {
          for (var toll in trip.tolls) {
            if (_checkPorticoMatch(toll.name, cPortico)) {
              final difference = toll.timestamp
                  .difference(cDateTime)
                  .inMinutes
                  .abs();
              if (difference <= 15) {
                // Ventana flexible de 15 minutos
                isMatched = true;
                totalMatched += cCost;
                break;
              }
            }
          }
        }
        if (isMatched) break;
      }

      final detail = {
        'date': cDateStr,
        'time': cTimeStr,
        'portico': cPortico,
        'cost': cCost,
        'status': isMatched ? 'Correcto' : 'Discrepancia',
      };
      auditedDetails.add(detail);
      if (!isMatched) {
        discrepancies.add(detail);
      }
    }

    final double reconciliationRate = totalBilled > 0
        ? (totalMatched / totalBilled) * 100
        : 0.0;
    final String finalStatus = reconciliationRate >= 100
        ? 'Conciliado'
        : (reconciliationRate > 0 ? 'Discrepancia Parcial' : 'Sin Registro');

    // Determinar periodo
    final firstDate = DateTime.parse(extractedCrossings.first['date']);
    final lastDate = DateTime.parse(extractedCrossings.last['date']);
    final months = [
      'Ene',
      'Feb',
      'Mar',
      'Abr',
      'May',
      'Jun',
      'Jul',
      'Ago',
      'Sep',
      'Oct',
      'Nov',
      'Dic',
    ];
    String period = '';
    if (firstDate.month == lastDate.month) {
      period = '${months[firstDate.month - 1]} ${firstDate.year}';
    } else {
      period =
          '${months[firstDate.month - 1]} - ${months[lastDate.month - 1]} ${firstDate.year}';
    }

    String aiReport = '';

    // 2. BYPASS INSTANTÁNEO SI HAY 100% DE COINCIDENCIA (AHORRA TIEMPO Y COSTE DE API)
    if (reconciliationRate >= 100) {
      aiReport =
          '### ¡Conciliación Perfecta! 🛡️\n\n'
          'Todos los cobros de la boleta coinciden perfectamente con los viajes registrados en el GPS del vehículo **$patent**.\n\n'
          '* **Cobros Auditados:** ${extractedCrossings.length} tránsitos.\n'
          '* **Total Conciliado:** \$${totalMatched.toStringAsFixed(0)} (100% OK).\n'
          '* **Estado:** No se detectan anomalías ni cobros fantasma.';
    } else {
      // 3. INVOCACIÓN HÍBRIDA OPTIMIZADA (SOLO DISCREPANCIAS Y PROMPT CORTO)
      try {
        // Filtrar viajes GPS para enviar únicamente los días con discrepancias
        final Set<String> discrepancyDates = discrepancies
            .map((d) => d['date'] as String)
            .toSet();
        final tripsOnDiscrepancyDays = trips
            .where((t) {
              final tripDateStr = DateFormat('yyyy-MM-dd').format(t.date);
              return discrepancyDates.contains(tripDateStr) &&
                  t.vehicleName
                      .replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')
                      .toUpperCase()
                      .contains(targetPatentClean);
            })
            .map(
              (t) => {
                'date': DateFormat('yyyy-MM-dd').format(t.date),
                'tolls': t.tolls
                    .map(
                      (toll) => {
                        'name': toll.name,
                        'cost': toll.cost,
                        'timestamp': toll.timestamp.toIso8601String(),
                      },
                    )
                    .toList(),
              },
            )
            .toList();
        final prompt =
            '''
Eres un auditor experto de peajes de autopistas de Santiago de Chile. Tu objetivo es redactar un análisis breve y conciso de auditoría en español ("aiReport") explicando los cobros no conciliados con el GPS del vehículo.

Resumen:
- Concesionaria: $concessionaire
- Vehículo Patente: $patent
- Total Facturado: \$${totalBilled.toStringAsFixed(2)}
- Total Conciliado (correcto): \$${totalMatched.toStringAsFixed(2)}
- Tasa Coincidencia: ${reconciliationRate.toStringAsFixed(1)}%
- Total Tránsitos: ${extractedCrossings.length}
- Total Discrepancias (no encontrados en GPS): ${discrepancies.length}

Detalle de Cobros con Discrepancia:
${jsonEncode(discrepancies)}

Viajes de GPS registrados únicamente en los días con discrepancias:
${jsonEncode(tripsOnDiscrepancyDays)}

Instrucciones para redactar el "aiReport":
1. Sé extremadamente breve y conciso (máximo 120 palabras).
2. Explica brevemente la causa más probable de las discrepancias específicas encontradas.
3. Si no hay viajes de GPS en esos días, alerta de "Falta de Registro GPS o Tránsito Fantasma/Sospecha de Clonación".
4. Retorna la respuesta en formato JSON utilizando exactamente el siguiente esquema de una sola clave:
{
  "aiReport": "Tu informe conciso en español con viñetas breves..."
}
''';

        final responseText = (await _generateContentWithFallback(prompt)).trim();

        final Map<String, dynamic> aiResult = _cleanAndDecodeJson(responseText);
        aiReport = aiResult['aiReport'] ?? 'Sin comentarios adicionales.';
      } catch (e) {
        debugPrint('Error en auditoría con IA: $e');
        // Fallback local corto si hay error de API o red
        aiReport =
            '### Auditoría (Resumen Local) 📋\n\n'
            'Se detectaron discrepancias entre los cobros y el GPS:\n\n'
            '* **Total Facturado:** \$${totalBilled.toStringAsFixed(0)}\n'
            '* **Total Conciliado:** \$${totalMatched.toStringAsFixed(0)} (${reconciliationRate.toStringAsFixed(1)}% de coincidencia)\n\n'
            '**Discrepancias principales:**\n'
            '${discrepancies.take(3).map((d) => '- ${d['date']} ${d['time']}: **${d['portico']}** (Costo: \$${(d['cost'] as num).toStringAsFixed(0)})').join('\n')}'
            '${discrepancies.length > 3 ? '\n- *Y ${discrepancies.length - 3} cobros más con diferencias.*' : ''}\n\n'
            '*Nota: No se pudo conectar con el motor de IA de OpenAI, se muestran las discrepancias calculadas localmente.*';
      }
    }

    // Persistir en Firestore
    final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
    final firestore = FirebaseFirestore.instance;

    await firestore
        .collection('usuarios')
        .doc(userId)
        .collection('audited_invoices')
        .add({
          'concessionaire': concessionaire,
          'period': period,
          'patent': patent,
          'totalBilled': totalBilled,
          'totalMatched': totalMatched,
          'status': finalStatus,
          'reconciliationRate': reconciliationRate,
          'uploadDate': DateTime.now().toIso8601String(),
          'details': auditedDetails,
          'aiReport': aiReport,
          'auditedBy': _ia.ultimoModelo ?? 'OpenAI',
        });
  }

  // --- PASO 1: SUBIR LA BOLETA ---

  /// Pregunta si la boleta viene de un archivo o de una foto nueva.
  Future<void> _elegirOrigenBoleta() async {
    final origen = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.tarjeta),
        ),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: Icon(Icons.upload_file, color: AppColors.primario),
                title: Text(
                  'Elegir archivo',
                  style: TextStyle(color: AppColors.texto),
                ),
                subtitle: Text(
                  'PDF, CSV, XLSX o imagen',
                  style: TextStyle(color: AppColors.textoSecundario),
                ),
                onTap: () => Navigator.pop(context, 'archivo'),
              ),
              ListTile(
                leading: Icon(Icons.photo_camera_outlined, color: AppColors.primario),
                title: Text(
                  'Tomar fotografía',
                  style: TextStyle(color: AppColors.texto),
                ),
                onTap: () => Navigator.pop(context, 'camara'),
              ),
            ],
          ),
        ),
      ),
    );
    if (origen == 'archivo') await _elegirArchivoBoleta();
    if (origen == 'camara') await _tomarFotoBoleta();
  }

  Future<void> _elegirArchivoBoleta() async {
    final FilePickerResult? result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'csv', 'xlsx', 'jpg', 'jpeg', 'png'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) {
      _mostrarError('No se pudieron leer los bytes del archivo seleccionado.');
      return;
    }
    final nombre = file.name.toLowerCase();
    _irAlPaso2(
      nombre: file.name,
      bytes: file.bytes!,
      esImagen: nombre.endsWith('.jpg') ||
          nombre.endsWith('.jpeg') ||
          nombre.endsWith('.png'),
    );
  }

  Future<void> _tomarFotoBoleta() async {
    final foto = await ImagePicker().pickImage(
      source: ImageSource.camera,
      imageQuality: 85,
    );
    if (foto == null) return;
    _irAlPaso2(
      nombre: foto.name,
      bytes: await foto.readAsBytes(),
      esImagen: true,
    );
  }

  void _irAlPaso2({
    required String nombre,
    required Uint8List bytes,
    required bool esImagen,
  }) {
    if (!mounted) return;
    setState(() {
      _boletaNombre = nombre;
      _boletaBytes = bytes;
      _boletaEsImagen = esImagen;
      _pasoBoleta = 2;
    });
  }

  void _volverAlPaso1() {
    setState(() {
      _pasoBoleta = 1;
      _boletaNombre = null;
      _boletaBytes = null;
      _boletaEsImagen = false;
      _boletaDesde = null;
      _boletaHasta = null;
    });
  }

  // --- PASO 2: COMPARAR LA BOLETA CON EL PERÍODO Y VEHÍCULO ELEGIDOS ---

  Future<void> _compararBoleta() async {
    final fileBytes = _boletaBytes;
    final fileName = _boletaNombre;
    final desde = _boletaDesde;
    final hasta = _boletaHasta;
    final patenteElegida = _selectedPatente;
    if (fileBytes == null || fileName == null || desde == null || hasta == null) {
      return;
    }
    try {
      setState(() => _isExtracting = true);

      String concessionaire = 'Autopista Central';
      String period = 'Marzo 2026';
      String patent = 'JHGK50';
      List<Map<String, dynamic>> extractedCrossings = [];

      final fileNameLower = fileName.toLowerCase();

      // 1. EXTRACCIÓN Y LECTURA
      try {
        if (_boletaEsImagen) {
          // Una foto no se puede leer localmente: la lee la IA (abajo).
          throw Exception('La boleta es una imagen.');
        } else if (fileNameLower.endsWith('.csv')) {
          concessionaire = 'Autopista Central';
          final csvText = utf8.decode(fileBytes);
          final lines = const LineSplitter().convert(csvText);

          if (lines.length <= 1) {
            throw Exception(
              'El archivo CSV está vacío o no contiene suficientes filas.',
            );
          }

          final sample = lines.first;
          final delimiter = sample.contains(';') ? ';' : ',';

          // Omitir cabecera (index 0)
          for (int i = 1; i < lines.length; i++) {
            final line = lines[i].trim();
            if (line.isEmpty) continue;

            final fields = line.split(delimiter);
            if (fields.length >= 11) {
              final String fPatent = fields[3].trim();
              final String fPortico = fields[4].trim();
              final String fDate = fields[7].trim(); // YYYY-MM-DD
              final String fTime = fields[8].trim(); // HH:MM:SS
              final String fCostRaw = fields[10].trim(); // Costo (512,34)

              patent = fPatent;
              final double cost = double.parse(
                fCostRaw.replaceAll('.', '').replaceAll(',', '.'),
              );

              extractedCrossings.add({
                'date': _normalizeInvoiceDate(fDate),
                'time': _normalizeInvoiceTime(fTime),
                'portico': fPortico,
                'cost': cost,
              });
            }
          }
        } else if (fileNameLower.endsWith('.xlsx')) {
          concessionaire = 'Vespucio Norte';
          final excel = Excel.decodeBytes(fileBytes);
          for (var table in excel.tables.keys) {
            final sheet = excel.tables[table]!;
            if (sheet.maxRows <= 1) continue;

            final headerRow = sheet.rows.first;
            int idxPatent = -1;
            int idxDate = -1;
            int idxTime = -1;
            int idxPortico = -1;
            int idxConcession = -1;
            int idxCost = -1;

            for (int i = 0; i < headerRow.length; i++) {
              final val =
                  headerRow[i]?.value?.toString().toLowerCase().trim() ?? '';
              if (val.contains('patente'))
                idxPatent = i;
              else if (val.contains('fecha'))
                idxDate = i;
              else if (val.contains('hora'))
                idxTime = i;
              else if (val.contains('portico') || val.contains('pórtico'))
                idxPortico = i;
              else if (val.contains('concesionaria'))
                idxConcession = i;
              else if (val.contains('valor') ||
                  val.contains('monto') ||
                  val.contains('importe'))
                idxCost = i;
            }

            if (idxPatent == -1) idxPatent = 0;
            if (idxDate == -1) idxDate = 1;
            if (idxTime == -1) idxTime = 2;
            if (idxPortico == -1) idxPortico = 4;
            if (idxConcession == -1) idxConcession = 6;
            if (idxCost == -1) idxCost = 8;

            for (int i = 1; i < sheet.rows.length; i++) {
              final row = sheet.rows[i];
              if (row.isEmpty || row.length <= idxCost) continue;

              final String fPatent =
                  row[idxPatent]?.value?.toString().trim() ?? '';
              final String fDate = row[idxDate]?.value?.toString().trim() ?? '';
              final String fTime = row[idxTime]?.value?.toString().trim() ?? '';
              final String fPortico =
                  row[idxPortico]?.value?.toString().trim() ?? '';
              final String fConcession = idxConcession < row.length
                  ? (row[idxConcession]?.value?.toString().trim() ?? '')
                  : '';
              final String fCostRaw =
                  row[idxCost]?.value?.toString().trim() ?? '';

              if (fPatent.isEmpty || fDate.isEmpty || fCostRaw.isEmpty)
                continue;

              patent = fPatent;
              if (fConcession.isNotEmpty) {
                if (fConcession.toUpperCase() == 'AVN') {
                  concessionaire = 'Vespucio Norte';
                } else if (fConcession.toUpperCase() == 'AVS') {
                  concessionaire = 'Vespucio Sur';
                }
              }

              final double cost = double.parse(
                fCostRaw.replaceAll('.', '').replaceAll(',', '.'),
              );

              extractedCrossings.add({
                'date': _normalizeInvoiceDate(fDate),
                'time': _normalizeInvoiceTime(fTime),
                'portico': fPortico,
                'cost': cost,
              });
            }
          }
        } else if (fileNameLower.endsWith('.pdf')) {
          // Cargar documento PDF localmente
          final PdfDocument document = PdfDocument(inputBytes: fileBytes);
          final PdfTextExtractor extractor = PdfTextExtractor(document);
          final String text = extractor.extractText();
          document.dispose();

          final lines = const LineSplitter().convert(text);

          // Detectar tipo de boleta en base a su contenido
          if (text.contains('CN ') ||
              text.contains('COSTANERA') ||
              fileNameLower.contains('costanera')) {
            concessionaire = 'Costanera Norte';

            for (int i = 0; i < lines.length; i++) {
              final line = lines[i].trim();
              // Formato de fecha y hora: DD/MM/AAAA HH:MM
              if (RegExp(r'^\d{2}/\d{2}/\d{4}\s+\d{2}:\d{2}$').hasMatch(line)) {
                if (i + 5 < lines.length) {
                  final String dateTimeStr = line;
                  final String fPortico = lines[i + 2].trim();
                  final String fCostRaw = lines[i + 4].trim();
                  final String fPatent = lines[i + 5].trim();

                  if (fCostRaw.contains('\$') && fPatent.length == 6) {
                    final dateTimeParts = dateTimeStr.split(RegExp(r'\s+'));

                    final double cost = double.parse(
                      fCostRaw
                          .replaceAll('\$', '')
                          .replaceAll('.', '')
                          .replaceAll(',', '.')
                          .trim(),
                    );

                    patent = fPatent;
                    extractedCrossings.add({
                      'date': _normalizeInvoiceDate(dateTimeParts[0]),
                      'time': _normalizeInvoiceTime(dateTimeParts[1]),
                      'portico': fPortico,
                      'cost': cost,
                    });

                    i += 5; // Saltar líneas procesadas
                  }
                }
              }
            }
          } else if (text.contains('VESPUCIO SUR') ||
              text.contains('VS ') ||
              fileNameLower.contains('vespucio_sur') ||
              fileNameLower.contains('vespucio sur')) {
            concessionaire = 'Vespucio Sur';

            for (int i = 0; i < lines.length; i++) {
              final line = lines[i].trim();
              // Formato de fecha y hora: DD/MM/AAAA HH:MM
              if (RegExp(r'^\d{2}/\d{2}/\d{4}\s+\d{2}:\d{2}$').hasMatch(line)) {
                if (i + 5 < lines.length) {
                  final String dateTimeStr = line;
                  final String fPortico = lines[i + 2].trim();
                  final String fCostRaw = lines[i + 4].trim();
                  final String fPatent = lines[i + 5].trim();

                  if (fCostRaw.contains('\$') && fPatent.length == 6) {
                    final dateTimeParts = dateTimeStr.split(RegExp(r'\s+'));

                    final double cost = double.parse(
                      fCostRaw
                          .replaceAll('\$', '')
                          .replaceAll('.', '')
                          .replaceAll(',', '.')
                          .trim(),
                    );

                    patent = fPatent;
                    extractedCrossings.add({
                      'date': _normalizeInvoiceDate(dateTimeParts[0]),
                      'time': _normalizeInvoiceTime(dateTimeParts[1]),
                      'portico': fPortico,
                      'cost': cost,
                    });

                    i += 5; // Saltar líneas procesadas
                  }
                }
              }
            }
          } else if (text.contains('VESPUCIO NORTE') ||
              fileNameLower.contains('vespucio_norte') ||
              fileNameLower.contains('vespucio norte')) {
            concessionaire = 'Vespucio Norte';

            // Expresión regular global sin espacios para el texto corrido de Syncfusion
            final regex = RegExp(
              r'([A-Z0-9]{6})(\d{2}-\d{2}-\d{4})(\d{2}:\d{2}:\d{2})(O-P|P-O)(\d+)(Laboral|Domingo|Sábado)(TBFP|TBP|TS)Normal\$\s*([\d\.,]+)',
            );

            for (final Match match in regex.allMatches(text)) {
              final String fPatent = match.group(1)!;
              final String fDate = match.group(2)!;
              final String fTime = match.group(3)!;
              final String fPortico = match.group(5)!;
              final String fCostRaw = match.group(8)!;

              patent = fPatent;
              final double cost = double.parse(
                fCostRaw.replaceAll('.', '').replaceAll(',', '.').trim(),
              );

              extractedCrossings.add({
                'date': _normalizeInvoiceDate(fDate),
                'time': _normalizeInvoiceTime(fTime),
                'portico': fPortico,
                'cost': cost,
              });
            }
          } else {
            throw Exception(
              'No se pudo identificar la estructura de la autopista en el documento.',
            );
          }
        }

        if (extractedCrossings.isEmpty) {
          throw Exception(
            'No se detectaron transacciones legibles localmente.',
          );
        }
      } catch (localParsingError) {
        if (_useAI) {
          // ==========================================
          // FALLBACK A IA (EXTRACCIÓN INTELIGENTE)
          // ==========================================
          if (mounted && !_boletaEsImagen) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Formato no reconocido. Analizando con Inteligencia Artificial...',
                ),
                backgroundColor: AppColors.primario,
                duration: Duration(seconds: 3),
              ),
            );
          }

          String rawText = '';
          EvidenciaArchivo? imagen;
          if (_boletaEsImagen) {
            imagen = EvidenciaArchivo(
              fileNameLower.endsWith('.png') ? 'image/png' : 'image/jpeg',
              fileBytes,
              nombre: fileName,
            );
          } else if (fileNameLower.endsWith('.pdf')) {
            final PdfDocument document = PdfDocument(inputBytes: fileBytes);
            rawText = PdfTextExtractor(document).extractText();
            document.dispose();
          } else if (fileNameLower.endsWith('.xlsx')) {
            final excel = Excel.decodeBytes(fileBytes);
            for (var table in excel.tables.keys) {
              final sheet = excel.tables[table]!;
              for (var row in sheet.rows) {
                rawText +=
                    row.map((c) => c?.value?.toString() ?? '').join(' ') +
                    '\\n';
              }
            }
          } else {
            rawText = utf8.decode(fileBytes, allowMalformed: true);
          }

          if (rawText.isEmpty && imagen == null)
            throw Exception('No se pudo leer el contenido del archivo.');

          final aiExtracted = await _extractDataWithAi(
            rawText,
            fileName,
            imagen: imagen,
          );
          extractedCrossings = (aiExtracted['crossings'] as List)
              .map((e) => _normalizeCrossing(Map<String, dynamic>.from(e)))
              .toList();
          patent = aiExtracted['patent'] ?? 'Desconocida';
          concessionaire =
              aiExtracted['concessionaire'] ?? 'Autopista Genérica';
        } else {
          // Re-throw the original error if AI is disabled
          throw Exception(
            'Error local: \$localParsingError. Activa "Auditar con IA" para soportar formatos desconocidos.',
          );
        }
      }

      // 1.5. SOLO LOS COBROS DEL PERÍODO ELEGIDO (fechas "YYYY-MM-DD")
      final formatoDia = DateFormat('yyyy-MM-dd');
      final desdeStr = formatoDia.format(desde);
      final hastaStr = formatoDia.format(hasta);
      extractedCrossings = extractedCrossings.where((c) {
        final d = c['date'] as String;
        return d.compareTo(desdeStr) >= 0 && d.compareTo(hastaStr) <= 0;
      }).toList();
      if (extractedCrossings.isEmpty) {
        final f = DateFormat('dd/MM/yyyy');
        throw Exception(
          'La boleta no tiene cobros entre el ${f.format(desde)} y el '
          '${f.format(hasta)}. Revisa el período elegido.',
        );
      }

      // La auditoría queda a nombre del vehículo elegido.
      if (patenteElegida != null) patent = patenteElegida;

      // 2. CONCILIACIÓN CON GPS EN FIRESTORE
      final userId = FirebaseAuth.instance.currentUser?.uid ?? 'anonymous';
      final firestore = FirebaseFirestore.instance;

      final tripsSnapshot = await firestore
          .collection('usuarios')
          .doc(userId)
          .collection('trips')
          .get();

      // Solo los viajes del vehículo elegido.
      final List<TripHistory> trips = tripsSnapshot.docs
          .map((doc) => TripHistory.fromFirestore(doc))
          .where(
            (t) =>
                patenteElegida == null ||
                viajeEsDeVehiculo(t.vehicleName, patenteElegida),
          )
          .toList();

      if (_useAI) {
        await _runAiAudit(
          extractedCrossings: extractedCrossings,
          trips: trips,
          patent: patent,
          concessionaire: concessionaire,
        );
      } else {
        // Ordenar cruces extraídos cronológicamente por fecha y hora antes de conciliar
        extractedCrossings.sort((a, b) {
          final dateCompare = a['date'].compareTo(b['date']);
          if (dateCompare != 0) return dateCompare;
          return a['time'].compareTo(b['time']);
        });

        List<Map<String, dynamic>> auditedDetails = [];
        double totalBilled = 0.0;
        double totalMatched = 0.0;

        for (var crossing in extractedCrossings) {
          final String cDateStr = crossing['date'];
          final String cTimeStr = crossing['time'];
          final String cPortico = crossing['portico'];
          final double cCost = crossing['cost'];

          totalBilled += cCost;

          final cDateTime = DateTime.parse('$cDateStr $cTimeStr');
          bool isMatched = false;

          for (var trip in trips) {
            final tripDateStr = DateFormat('yyyy-MM-dd').format(trip.date);
            if (tripDateStr == cDateStr) {
              for (var toll in trip.tolls) {
                if (_checkPorticoMatch(toll.name, cPortico)) {
                  final difference = toll.timestamp
                      .difference(cDateTime)
                      .inMinutes
                      .abs();
                  if (difference <= 15) {
                    // Ventana flexible de 15 minutos
                    isMatched = true;
                    totalMatched += cCost;
                    break;
                  }
                }
              }
            }
            if (isMatched) break;
          }

          auditedDetails.add({
            'date': cDateStr,
            'time': cTimeStr,
            'portico': cPortico,
            'cost': cCost,
            'status': isMatched ? 'Correcto' : 'Discrepancia',
          });
        }

        // 3. DETERMINAR PERIODO DE COBRO
        final firstDate = DateTime.parse(extractedCrossings.first['date']);
        final lastDate = DateTime.parse(extractedCrossings.last['date']);
        final months = [
          'Ene',
          'Feb',
          'Mar',
          'Abr',
          'May',
          'Jun',
          'Jul',
          'Ago',
          'Sep',
          'Oct',
          'Nov',
          'Dic',
        ];
        if (firstDate.month == lastDate.month) {
          period = '${months[firstDate.month - 1]} ${firstDate.year}';
        } else {
          period =
              '${months[firstDate.month - 1]} - ${months[lastDate.month - 1]} ${firstDate.year}';
        }

        final double reconciliationRate = totalBilled > 0
            ? (totalMatched / totalBilled) * 100
            : 0.0;
        final String finalStatus = reconciliationRate >= 100
            ? 'Conciliado'
            : (reconciliationRate > 0
                  ? 'Discrepancia Parcial'
                  : 'Sin Registro');

        // 4. PERSISTIR EN FIRESTORE
        await firestore
            .collection('usuarios')
            .doc(userId)
            .collection('audited_invoices')
            .add({
              'concessionaire': concessionaire,
              'period': period,
              'patent': patent,
              'totalBilled': totalBilled,
              'totalMatched': totalMatched,
              'status': finalStatus,
              'reconciliationRate': reconciliationRate,
              'uploadDate': DateTime.now().toIso8601String(),
              'details': auditedDetails,
            });
      }

      // Listo: se vuelve al paso 1, donde aparece en el historial.
      _volverAlPaso1();
      setState(() {
        _isExtracting = false;
        _activeSubTab = 1; // Ir a la subpestaña de auditorías automáticamente
      });

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _useAI
                  ? 'Auditoría con IA guardada con éxito'
                  : 'Auditoría clásica guardada con éxito',
            ),
            backgroundColor: AppColors.exito,
          ),
        );
      }
    } catch (e) {
      setState(() => _isExtracting = false);
      _mostrarError(e.toString().replaceAll('Exception:', ''));
    }
  }

  void _mostrarError(String mensaje) {
      if (mounted) {
        showDialog(
          context: context,
          builder: (context) => AlertDialog(
            backgroundColor: AppColors.superficie,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadios.tarjeta),
            ),
            title: Row(
              children: [
                Icon(Icons.warning_amber_rounded, color: AppColors.error),
                SizedBox(width: 10),
                Text(
                  'Fallo de Lectura',
                  style: TextStyle(color: AppColors.texto, fontSize: 17),
                ),
              ],
            ),
            content: Text(
              mensaje,
              style: TextStyle(color: AppColors.textoSecundario),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: Text(
                  'ENTENDIDO',
                  style: TextStyle(
                    color: AppColors.primario,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        );
      }
  }

  Future<void> _exportInvoiceToExcel(Map<String, dynamic> invoice) async {
    try {
      final concessionaire = invoice['concessionaire'] ?? 'Autopista';
      final period = invoice['period'] ?? 'Periodo';
      final patent = invoice['patent'] ?? 'Patente';
      final double totalBilled =
          (invoice['totalBilled'] as num?)?.toDouble() ?? 0.0;
      final double totalMatched =
          (invoice['totalMatched'] as num?)?.toDouble() ?? 0.0;
      final double reconciliationRate =
          (invoice['reconciliationRate'] as num?)?.toDouble() ?? 0.0;
      final status = invoice['status'] ?? 'Desconocido';
      final aiReport = invoice['aiReport'] ?? '';

      final detailsList = invoice['details'] as List?;
      final List<Map<String, dynamic>> details = detailsList != null
          ? detailsList.map((e) => Map<String, dynamic>.from(e as Map)).toList()
          : [];

      final excel = Excel.createExcel();

      // Hoja de Resumen
      excel.rename('Sheet1', 'Resumen');
      final Sheet sheetSummary = excel['Resumen'];

      // Estilos reutilizables
      final titleStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#4F46E5'),
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        fontSize: 14,
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );

      final labelStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#F1F5F9'),
        fontSize: 11,
        bold: true,
        horizontalAlign: HorizontalAlign.Right,
        verticalAlign: VerticalAlign.Center,
      );

      final valueStyle = CellStyle(
        fontSize: 11,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );

      final statusStyle = CellStyle(
        backgroundColorHex:
            status.toString().toLowerCase().contains('conciliado')
            ? ExcelColor.fromHexString('#D1FAE5')
            : ExcelColor.fromHexString('#FEE2E2'),
        fontColorHex: status.toString().toLowerCase().contains('conciliado')
            ? ExcelColor.fromHexString('#065F46')
            : ExcelColor.fromHexString('#991B1B'),
        fontSize: 11,
        bold: true,
        horizontalAlign: HorizontalAlign.Left,
        verticalAlign: VerticalAlign.Center,
      );

      // Título del reporte
      final titleCell = sheetSummary.cell(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
      );
      titleCell.value = TextCellValue('Reporte de Auditoría e IA - $patent');
      titleCell.cellStyle = titleStyle;
      sheetSummary.setRowHeight(0, 35.0);
      sheetSummary.merge(
        CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0),
        CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: 0),
      );

      // Configuración de filas del resumen
      final summaryRows = [
        {'label': 'Concesionaria', 'value': concessionaire},
        {'label': 'Periodo', 'value': period},
        {'label': 'Patente', 'value': patent},
        {
          'label': 'Total Facturado',
          'value': '\$ ${totalBilled.toStringAsFixed(0)}',
        },
        {
          'label': 'Total Conciliado',
          'value': '\$ ${totalMatched.toStringAsFixed(0)}',
        },
        {
          'label': 'Tasa de Conciliación',
          'value': '${reconciliationRate.toStringAsFixed(1)}%',
        },
        {'label': 'Estado', 'value': status, 'type': 'status'},
      ];

      sheetSummary.setColumnWidth(0, 25.0);
      sheetSummary.setColumnWidth(1, 35.0);

      for (int i = 0; i < summaryRows.length; i++) {
        final rowData = summaryRows[i];
        final r = i + 2;
        sheetSummary.setRowHeight(r, 22.0);

        final cellLabel = sheetSummary.cell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
        );
        cellLabel.value = TextCellValue(rowData['label'] as String);
        cellLabel.cellStyle = labelStyle;

        final cellVal = sheetSummary.cell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r),
        );
        cellVal.value = TextCellValue(rowData['value'] as String);

        if (rowData['type'] == 'status') {
          cellVal.cellStyle = statusStyle;
        } else {
          cellVal.cellStyle = valueStyle;
        }
      }

      // Reporte de IA
      if (aiReport.isNotEmpty) {
        final aiTitleCell = sheetSummary.cell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 10),
        );
        aiTitleCell.value = TextCellValue('Reporte Analítico de IA (OpenAI)');
        aiTitleCell.cellStyle = CellStyle(
          bold: true,
          fontSize: 12,
          fontColorHex: ExcelColor.fromHexString('#4F46E5'),
          verticalAlign: VerticalAlign.Center,
        );
        sheetSummary.setRowHeight(10, 25.0);

        final aiContentCell = sheetSummary.cell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 11),
        );
        aiContentCell.value = TextCellValue(aiReport);
        aiContentCell.cellStyle = CellStyle(
          fontSize: 10,
          textWrapping: TextWrapping.WrapText,
          verticalAlign: VerticalAlign.Top,
        );

        sheetSummary.merge(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 11),
          CellIndex.indexByColumnRow(columnIndex: 5, rowIndex: 22),
        );
      }

      // Hoja de Detalles
      final Sheet sheetDetails = excel['Detalle de Cruces'];
      sheetDetails.setRowHeight(0, 28.0);

      final detailHeaders = ['Fecha', 'Hora', 'Pórtico', 'Costo', 'Estado'];
      final headerStyle = CellStyle(
        backgroundColorHex: ExcelColor.fromHexString('#4F46E5'),
        fontColorHex: ExcelColor.fromHexString('#FFFFFF'),
        fontSize: 11,
        bold: true,
        horizontalAlign: HorizontalAlign.Center,
        verticalAlign: VerticalAlign.Center,
      );

      for (int c = 0; c < detailHeaders.length; c++) {
        final cell = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: c, rowIndex: 0),
        );
        cell.value = TextCellValue(detailHeaders[c]);
        cell.cellStyle = headerStyle;
      }

      sheetDetails.setColumnWidth(0, 15.0); // Fecha
      sheetDetails.setColumnWidth(1, 12.0); // Hora
      sheetDetails.setColumnWidth(2, 35.0); // Pórtico
      sheetDetails.setColumnWidth(3, 15.0); // Costo
      sheetDetails.setColumnWidth(4, 18.0); // Estado

      for (int i = 0; i < details.length; i++) {
        final crossing = details[i];
        final isEven = i % 2 == 0;
        final baseBgColor = isEven ? '#F8FAFC' : '#FFFFFF';
        final r = i + 1;
        sheetDetails.setRowHeight(r, 20.0);

        // Fecha
        final cellFecha = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: r),
        );
        cellFecha.value = TextCellValue(crossing['date'] ?? '');
        cellFecha.cellStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString(baseBgColor),
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
        );

        // Hora
        final cellHora = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: 1, rowIndex: r),
        );
        cellHora.value = TextCellValue(crossing['time'] ?? '');
        cellHora.cellStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString(baseBgColor),
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
        );

        // Pórtico
        final cellPortico = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: 2, rowIndex: r),
        );
        cellPortico.value = TextCellValue(crossing['portico'] ?? '');
        cellPortico.cellStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString(baseBgColor),
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Left,
          verticalAlign: VerticalAlign.Center,
        );

        // Costo
        final cellCosto = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: 3, rowIndex: r),
        );
        final costVal = (crossing['cost'] as num?)?.toDouble() ?? 0.0;
        cellCosto.value = TextCellValue('\$ ${costVal.toStringAsFixed(0)}');
        cellCosto.cellStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString(baseBgColor),
          fontSize: 10,
          horizontalAlign: HorizontalAlign.Right,
          verticalAlign: VerticalAlign.Center,
        );

        // Estado
        final cellEstado = sheetDetails.cell(
          CellIndex.indexByColumnRow(columnIndex: 4, rowIndex: r),
        );
        final crossingStatus = crossing['status'] ?? '';
        cellEstado.value = TextCellValue(crossingStatus);

        String statusBgColor = baseBgColor;
        String statusTextColor = '#000000';
        if (crossingStatus.toString().toLowerCase().contains('conciliado')) {
          statusBgColor = '#D1FAE5';
          statusTextColor = '#065F46';
        } else if (crossingStatus.toString().toLowerCase().contains(
              'excedido',
            ) ||
            crossingStatus.toString().toLowerCase().contains('discrepancia') ||
            crossingStatus.toString().toLowerCase().contains('falta')) {
          statusBgColor = '#FEE2E2';
          statusTextColor = '#991B1B';
        }

        cellEstado.cellStyle = CellStyle(
          backgroundColorHex: ExcelColor.fromHexString(statusBgColor),
          fontColorHex: ExcelColor.fromHexString(statusTextColor),
          fontSize: 10,
          bold: true,
          horizontalAlign: HorizontalAlign.Center,
          verticalAlign: VerticalAlign.Center,
        );
      }

      final bytes = excel.encode();
      if (bytes == null) {
        throw Exception('Error al codificar el archivo Excel.');
      }

      final cleanConcessionaire = concessionaire.replaceAll(
        RegExp(r'[^a-zA-Z0-9]'),
        '_',
      );
      final cleanPeriod = period.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '_');
      final String fileName =
          'reporte_auditoria_${cleanConcessionaire}_${cleanPeriod}_$patent.xlsx';

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Generando archivo Excel...'),
          duration: Duration(seconds: 1),
        ),
      );

      await saveFileBytes(bytes: Uint8List.fromList(bytes), fileName: fileName);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reporte exportado con éxito'),
            backgroundColor: AppColors.exito,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error al exportar Excel: $e'),
            backgroundColor: AppColors.error,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.fondo,
      body: Column(
        children: [
          // Lo único fijo es el encabezado (logo, notificaciones y perfil). El
          // título, los botones de las pestañas y los filtros van dentro del
          // contenido, así que se desplazan con él.
          const EncabezadoTagOk(),
          Expanded(
            child: _activeSubTab == 0 ? _buildReportsTab() : _buildAuditsTab(),
          ),
        ],
      ),
    );
  }

  /// Título de la página y botones de las dos pestañas. Va como primer
  /// elemento del contenido desplazable de cada pestaña.
  Widget _encabezadoDePagina() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
          child: Text(
            'Auditoría y Reportes',
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        _buildSubTabBar(),
      ],
    );
  }

  /// Contenido de una pestaña en un estado sin lista (cargando, vacío...): se
  /// muestra igual dentro de una lista, para que el título y los botones de las
  /// pestañas sigan apareciendo arriba.
  Widget _conEncabezadoDePagina(List<Widget> contenido) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [_encabezadoDePagina(), ...contenido],
    );
  }

  // Control deslizante de Subpestañas Premium
  Widget _buildSubTabBar() {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.superficie.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(AppRadios.control),
        border: Border.all(color: Colors.transparent),
      ),
      child: Row(
        children: [
          Expanded(
            child: _buildSubTabItem(0, 'Consumo e Historial', Icons.bar_chart),
          ),
          Expanded(
            child: _buildSubTabItem(
              1,
              'Auditoría de Boletas',
              Icons.check_circle_outline,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubTabItem(int index, String title, IconData icon) {
    final isSelected = _activeSubTab == index;
    return GestureDetector(
      onTap: () {
        setState(() {
          _activeSubTab = index;
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primario : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadios.icono),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, color: isSelected ? AppColors.sobrePrimario : AppColors.textoSecundario, size: 16),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                color: isSelected ? AppColors.sobrePrimario : AppColors.textoSecundario,
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- SUBPESTAÑA 1: REPORTES Y CONSUMO ---

  Widget _buildReportsTab() {
    return StreamBuilder<List<TripHistory>>(
      stream: _historyService.getTripHistory(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return _conEncabezadoDePagina(const [
            Padding(
              padding: EdgeInsets.only(top: 80),
              child: Center(child: CircularProgressIndicator()),
            ),
          ]);
        }
        if (!snapshot.hasData || snapshot.data!.isEmpty) {
          return _conEncabezadoDePagina([
            SizedBox(height: 360, child: _buildEmptyState(AppColors.textoSecundario)),
          ]);
        }

        final allTrips = snapshot.data!;
        final filteredTrips = allTrips.where(_shouldKeepTrip).toList();

        // Calcular desglose exacto por autopista
        final Map<String, double> highwayCosts = {};
        final Map<String, int> highwayTollsCount = {};

        for (var trip in filteredTrips) {
          for (var toll in trip.tolls) {
            final hw = _classifyHighway(toll.name);
            highwayCosts[hw] = (highwayCosts[hw] ?? 0.0) + toll.cost;
            highwayTollsCount[hw] = (highwayTollsCount[hw] ?? 0) + 1;
          }
        }

        final sortedHighways = highwayCosts.keys.toList()
          ..sort((a, b) => highwayCosts[b]!.compareTo(highwayCosts[a]!));

        final double totalSpent = filteredTrips.fold(
          0.0,
          (acc, trip) => acc + trip.totalCost,
        );

        return StreamBuilder<double>(
          stream: _historyService.getMonthlyLimit(),
          builder: (context, limitSnapshot) {
            if (!limitSnapshot.hasData) {
              return _conEncabezadoDePagina(const []);
            }

            final double monthlyLimit = limitSnapshot.data!;
            final double progress = (monthlyLimit > 0)
                ? (totalSpent / monthlyLimit).clamp(0.0, 1.1)
                : 0.0;

            return ListView(
                    padding: const EdgeInsets.only(bottom: 24),
                    children: [
                      _encabezadoDePagina(),
                      _buildSelectorVehiculo(),
                      _buildFiltersBar(),
                      _buildTotalSpentCard(
                        totalSpent,
                        filteredTrips.length,
                        progress,
                        monthlyLimit,
                        AppColors.texto,
                        AppColors.textoSecundario,
                      ),
                      if (filteredTrips.isNotEmpty) ...[
                        _buildHighwayBreakdownCard(
                          highwayCosts,
                          highwayTollsCount,
                          sortedHighways,
                          totalSpent,
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 12.0,
                          ),
                          child: Text(
                            'VIAJES COINCIDENTES (${filteredTrips.length})',
                            style: TextStyle(
                              color: AppColors.textoSecundario,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ],
                      if (filteredTrips.isEmpty)
                        _buildFilteredEmptyState(AppColors.textoSecundario)
                      else
                        ...filteredTrips.map(
                          (trip) => Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16.0,
                            ),
                            child: _buildTripCard(
                              context,
                              trip,
                              AppColors.superficie,
                              AppColors.texto,
                              AppColors.textoSecundario,
                            ),
                          ),
                        ),
                    ],
            );
          },
        );
      },
    );
  }

  // --- SUBPESTAÑA 2: AUDITORÍA DE BOLETAS MENSUALES ---

  Widget _buildAuditsTab() {
    if (_isExtracting) {
      return _conEncabezadoDePagina([SizedBox(height: 360, child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 20),
            Text(
              'Extrayendo datos de boleta...',
              style: TextStyle(
                color: AppColors.texto,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Conciliando registros con el GPS local...',
              style: TextStyle(color: AppColors.textoSecundario, fontSize: 13),
            ),
          ],
        ),
      ))]);
    }

    // Paso 2: período y vehículo a comparar (sin historial debajo).
    if (_pasoBoleta == 2) {
      return ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          _encabezadoDePagina(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _tituloPaso('Paso 2', alVolver: _volverAlPaso1),
                _buildPaso2Card(),
              ],
            ),
          ),
        ],
      );
    }

    return StreamBuilder<List<Map<String, dynamic>>>(
      stream: _getAuditedInvoices(),
      builder: (context, snapshot) {
        final todasLasBoletas = snapshot.data ?? [];
        // Las boletas auditadas no se filtran por patente: se ven todas.
        final auditedInvoices = todasLasBoletas;

        return ListView(
          padding: const EdgeInsets.only(bottom: 24),
          children: [
            _encabezadoDePagina(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
            // Paso 1: subir la boleta
            _tituloPaso('Paso 1'),
            _buildUploadCard(),
            const SizedBox(height: 24),
            Text(
              'HISTORIAL DE AUDITORÍAS (${auditedInvoices.length})',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppColors.textoSecundario,
                fontSize: 11,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.8,
              ),
            ),
            const SizedBox(height: 12),
            if (auditedInvoices.isEmpty && todasLasBoletas.isNotEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'Ninguna boleta corresponde a este vehículo.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textoSecundario, fontSize: 12),
                ),
              )
            else if (auditedInvoices.isEmpty)
              _buildEmptyAuditsState()
            else
              ...auditedInvoices.map((inv) => _buildAuditedInvoiceCard(inv)),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  /// Título de cada paso ("Paso 1", "Paso 2"). Con [alVolver] lleva una
  /// flecha para regresar al paso anterior.
  Widget _tituloPaso(String titulo, {VoidCallback? alVolver}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 12),
      child: Row(
        children: [
          if (alVolver != null) ...[
            InkWell(
              borderRadius: BorderRadius.circular(AppRadios.icono),
              onTap: alVolver,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.arrow_back_ios_new,
                  size: 18,
                  color: AppColors.texto,
                ),
              ),
            ),
            const SizedBox(width: 6),
          ],
          Text(
            titulo,
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 18,
              fontWeight: FontWeight.bold,
            ),
          ),
        ],
      ),
    );
  }

  /// Tarjeta de los dos pasos: el ícono de IA arriba y, debajo, [contenido].
  Widget _tarjetaPaso(List<Widget> contenido) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        border: Border.all(color: AppColors.borde),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Center(
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.primario,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.hub_outlined,
                color: AppColors.sobrePrimario,
                size: 30,
              ),
            ),
          ),
          const SizedBox(height: 16),
          ...contenido,
        ],
      ),
    );
  }

  Widget _botonPaso(
    String texto, {
    required VoidCallback? alPresionar,
    required Color color,
    required Color colorTexto,
  }) {
    return Center(
      child: FilledButton(
        onPressed: alPresionar,
        style: FilledButton.styleFrom(
          backgroundColor: color,
          foregroundColor: colorTexto,
          disabledBackgroundColor: AppColors.barraInactiva,
          disabledForegroundColor: AppColors.deshabilitado,
          padding: const EdgeInsets.symmetric(horizontal: 36, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadios.control),
          ),
        ),
        child: Text(
          texto,
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
      ),
    );
  }

  /// Paso 1: subir la boleta (archivo o fotografía).
  Widget _buildUploadCard() {
    return _tarjetaPaso([
      Text(
        'Compara tu boleta con inteligencia artificial',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.texto,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'Selecciona un archivo de tu dispositivo, o toma una fotografía del '
        'documento que quieres comparar',
        textAlign: TextAlign.center,
        style: TextStyle(color: AppColors.textoSecundario, fontSize: 12),
      ),
      const SizedBox(height: 20),
      _botonPaso(
        'Subir archivo',
        alPresionar: _elegirOrigenBoleta,
        color: AppColors.primario,
        colorTexto: AppColors.sobrePrimario,
      ),
    ]);
  }

  /// Paso 2: período (desde / hasta) y vehículo con que se compara la boleta.
  Widget _buildPaso2Card() {
    final listo = _boletaDesde != null && _boletaHasta != null;
    return _tarjetaPaso([
      Text(
        'Selecciona el período y vehículo a comparar',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: AppColors.texto,
          fontSize: 15,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 8),
      // La boleta que se subió en el paso 1.
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _boletaEsImagen ? Icons.image_outlined : Icons.description_outlined,
            size: 14,
            color: AppColors.textoSecundario,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              _boletaNombre ?? '',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: AppColors.textoSecundario, fontSize: 11),
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      Row(
        children: [
          Expanded(
            child: _campoFecha(
              'Desde',
              _boletaDesde,
              () => _elegirFechaBoleta(desde: true),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: _campoFecha(
              'Hasta',
              _boletaHasta,
              () => _elegirFechaBoleta(desde: false),
            ),
          ),
        ],
      ),
      const SizedBox(height: 20),
      Text(
        'Selecciona vehículo',
        style: TextStyle(
          color: AppColors.texto,
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 4),
      _buildSelectorVehiculo(conMargen: false, conIcono: true),
      const SizedBox(height: 20),
      _botonPaso(
        'Comparar boleta',
        alPresionar: listo ? _compararBoleta : null,
        color: AppColors.exito,
        colorTexto: AppColors.fondo,
      ),
      if (!listo) ...[
        const SizedBox(height: 8),
        Text(
          'Elige las dos fechas para comparar.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textoSecundario, fontSize: 11),
        ),
      ],
    ]);
  }

  Widget _campoFecha(String etiqueta, DateTime? fecha, VoidCallback alTocar) {
    final elegida = fecha != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          etiqueta,
          style: TextStyle(color: AppColors.textoSecundario, fontSize: 12),
        ),
        const SizedBox(height: 6),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadios.control),
          onTap: alTocar,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.fondo,
              borderRadius: BorderRadius.circular(AppRadios.control),
              border: Border.all(
                color: elegida ? AppColors.primario : AppColors.borde,
                width: elegida ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.calendar_today_outlined,
                  size: 16,
                  color: AppColors.textoSecundario,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    elegida
                        ? DateFormat('dd/MM/yyyy').format(fecha)
                        : 'dd/mm/aaaa',
                    style: TextStyle(
                      color: elegida ? AppColors.texto : AppColors.deshabilitado,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// Elige "Desde" o "Hasta". "Hasta" no puede ser anterior a "Desde": si
  /// queda así, se borra la otra fecha para elegirla de nuevo.
  Future<void> _elegirFechaBoleta({required bool desde}) async {
    final hoy = DateTime.now();
    final primera = desde ? DateTime(2020) : (_boletaDesde ?? DateTime(2020));
    var inicial = (desde ? _boletaDesde : _boletaHasta) ?? hoy;
    if (inicial.isBefore(primera)) inicial = primera;
    if (inicial.isAfter(hoy)) inicial = hoy;

    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: primera,
      lastDate: hoy,
      helpText: desde ? 'Desde' : 'Hasta',
    );
    if (elegida == null || !mounted) return;
    setState(() {
      if (desde) {
        _boletaDesde = elegida;
        if (_boletaHasta != null && _boletaHasta!.isBefore(elegida)) {
          _boletaHasta = null;
        }
      } else {
        _boletaHasta = elegida;
      }
    });
  }

  Widget _buildEmptyAuditsState() {
    return Container(
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: AppColors.superficie.withValues(alpha: 0.2),
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        border: Border.all(color: Colors.transparent),
      ),
      child: Column(
        children: [
          Icon(
            Icons.folder_open_outlined,
            color: AppColors.textoSecundario.withValues(alpha: 0.4),
            size: 48,
          ),
          const SizedBox(height: 14),
          Text(
            'Sin boletas auditadas',
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 13,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Sube tu primer archivo PDF, CSV o XLSX para conciliar tus gastos.',
            style: TextStyle(color: AppColors.textoSecundario, fontSize: 11),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  // Renderiza una boleta mensual auditada
  Widget _buildAuditedInvoiceCard(Map<String, dynamic> invoice) {
    final double billed = invoice['totalBilled'] ?? 0.0;
    final double matched = invoice['totalMatched'] ?? 0.0;
    final double rate = invoice['reconciliationRate'] ?? 0.0;
    final String status = invoice['status'] ?? 'Conciliado';
    final String dateStr = invoice['uploadDate'] ?? '';
    final String id = invoice['id'] ?? '';
    final String? aiReport = invoice['aiReport'];

    String formattedDate = '';
    if (dateStr.isNotEmpty) {
      formattedDate = DateFormat(
        'dd/MM/yyyy HH:mm',
      ).format(DateTime.parse(dateStr));
    }

    final details = (invoice['details'] as List? ?? [])
        .cast<Map<String, dynamic>>();

    Color statusColor = AppColors.exito; // Verde
    if (status.contains('Discrepancia')) {
      statusColor = Colors.orangeAccent;
    } else if (status.contains('Sin')) {
      statusColor = AppColors.error;
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        boxShadow: AppSombras.tarjeta,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          iconColor: AppColors.textoSecundario,
          collapsedIconColor: AppColors.textoSecundario,
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.primario.withValues(alpha: 0.15),
                  shape: BoxShape.circle,
                ),
                child: Icon(Icons.receipt_long, color: AppColors.primario, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      invoice['concessionaire'] ?? 'Boleta',
                      style: TextStyle(
                        color: AppColors.texto,
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Periodo: ${invoice['period']}',
                      style: TextStyle(color: AppColors.textoSecundario, fontSize: 11),
                    ),
                  ],
                ),
              ),
            ],
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 8.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total Boleta',
                      style: TextStyle(color: AppColors.textoSecundario, fontSize: 10),
                    ),
                    Text(
                      '\$${billed.toStringAsFixed(0)} CLP',
                      style: TextStyle(
                        color: AppColors.texto,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Conciliado GPS',
                      style: TextStyle(color: AppColors.textoSecundario, fontSize: 10),
                    ),
                    Text(
                      '\$${matched.toStringAsFixed(0)} CLP',
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${rate.toStringAsFixed(0)}% Match',
                    style: TextStyle(
                      color: statusColor,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.sombra,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Auditado el $formattedDate • Patente: ${invoice['patent']}',
                        style: TextStyle(color: AppColors.textoSecundario, fontSize: 10),
                      ),
                      Row(
                        children: [
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: const EdgeInsets.only(right: 12),
                            icon: Icon(
                              Icons.table_view_rounded,
                              color: AppColors.exito,
                              size: 18,
                            ),
                            tooltip: 'Exportar a Excel',
                            onPressed: () => _exportInvoiceToExcel(invoice),
                          ),
                          IconButton(
                            constraints: const BoxConstraints(),
                            padding: EdgeInsets.zero,
                            icon: Icon(
                              Icons.delete_outline,
                              color: AppColors.error,
                              size: 18,
                            ),
                            tooltip: 'Eliminar',
                            onPressed: () => _deleteAuditedInvoice(id),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Divider(color: AppColors.contenedorSuave, height: 16),
                  if (aiReport != null && aiReport.isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            AppColors.primario.withValues(alpha: 0.1),
                            AppColors.primario.withValues(alpha: 0.05),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
                        border: Border.all(
                          color: AppColors.primario.withValues(alpha: 0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.auto_awesome,
                                color: AppColors.primario,
                                size: 16,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'REPORTE ANALÍTICO DE IA (OPENAI)',
                                style: TextStyle(
                                  color: AppColors.primario,
                                  fontSize: 10,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 0.5,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _buildFormattedReport(aiReport),
                        ],
                      ),
                    ),
                    Divider(color: AppColors.contenedorSuave, height: 16),
                  ],
                  Text(
                    'DETALLE DE TRANSACCIONES AUDITADAS (AGRUPADO POR FECHA)',
                    style: TextStyle(
                      color: AppColors.textoSecundario,
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(height: 8),
                  ...() {
                    // Group details by date
                    final Map<String, List<Map<String, dynamic>>>
                    groupedDetails = {};
                    for (var tr in details) {
                      final date = tr['date'] ?? 'Sin Fecha';
                      groupedDetails.putIfAbsent(date, () => []).add(tr);
                    }

                    // Sort dates chronologically
                    final sortedDates = groupedDetails.keys.toList()..sort();

                    return sortedDates.map<Widget>((dateStr) {
                      final dateCrossings = groupedDetails[dateStr]!;
                      final double dateTotalCost = dateCrossings.fold(
                        0.0,
                        (acc, tr) => acc + (tr['cost'] as num).toDouble(),
                      );
                      final bool dateHasDiscrepancy = dateCrossings.any(
                        (tr) => tr['status'] != 'Correcto',
                      );
                      final String formattedDateHeader = _formatSpanishDate(
                        dateStr,
                      );

                      return Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        decoration: BoxDecoration(
                          color: AppColors.contenedorSuave,
                          borderRadius: BorderRadius.circular(AppRadios.icono),
                          border: Border.all(
                            color: Colors.transparent,
                          ),
                        ),
                        child: Theme(
                          data: Theme.of(
                            context,
                          ).copyWith(dividerColor: Colors.transparent),
                          child: ExpansionTile(
                            dense: true,
                            visualDensity: VisualDensity.compact,
                            iconColor: AppColors.textoSecundario,
                            collapsedIconColor: AppColors.textoSecundario,
                            title: Text(
                              formattedDateHeader,
                              style: TextStyle(
                                color: AppColors.texto,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              '${dateCrossings.length} peajes • \$${dateTotalCost.toStringAsFixed(0)} CLP',
                              style: TextStyle(color: AppColors.textoSecundario, fontSize: 10),
                            ),
                            leading: Icon(
                              dateHasDiscrepancy
                                  ? Icons.warning_amber_rounded
                                  : Icons.check_circle_outline,
                              color: dateHasDiscrepancy
                                  ? Colors.orangeAccent
                                  : AppColors.exito,
                              size: 18,
                            ),
                            childrenPadding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            children: dateCrossings.map<Widget>((tr) {
                              final double trCost = (tr['cost'] as num)
                                  .toDouble();
                              final String trStatus =
                                  tr['status'] ?? 'Correcto';
                              final bool isCorrect = trStatus == 'Correcto';

                              return Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6.0,
                                ),
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Text(
                                                tr['portico'] ?? 'Pórtico',
                                                style: TextStyle(
                                                  color: AppColors.texto,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 4,
                                                      vertical: 1,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: isCorrect
                                                      ? const Color(
                                                          0xFF10B981,
                                                        ).withValues(
                                                          alpha: 0.15,
                                                        )
                                                      : AppColors.error
                                                            .withValues(
                                                              alpha: 0.15,
                                                            ),
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                ),
                                                child: Text(
                                                  isCorrect
                                                      ? '✓ Match'
                                                      : '⚠ Sin registro GPS',
                                                  style: TextStyle(
                                                    color: isCorrect
                                                        ? const Color(
                                                            0xFF10B981,
                                                          )
                                                        : AppColors.error,
                                                    fontSize: 7,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Hora: ${tr['time']}',
                                            style: TextStyle(
                                              color: AppColors.textoSecundario,
                                              fontSize: 9,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      '\$${trCost.toStringAsFixed(0)}',
                                      style: TextStyle(
                                        color: isCorrect
                                            ? AppColors.texto.withValues(alpha: 0.8)
                                            : AppColors.error,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      );
                    });
                  }(),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- FILTROS DE CONSUMO Y DETALLES DE VIAJES ---

  /// Filtro de patentes, igual al de Mantenciones, Combustible y
  /// Estacionamientos: un botón por vehículo (el principal primero) y siempre
  /// uno elegido. Sin vehículos registrados no se muestra y Auditoría queda
  /// como antes. [conMargen] es falso si el contenedor ya tiene su margen.
  Widget _buildSelectorVehiculo({bool conMargen = true, bool conIcono = false}) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();
    return StreamBuilder<List<VehiculoModel>>(
      stream: VehiculoService().streamVehiculosUsuario(uid),
      builder: (context, snap) {
        final lista = snap.data ?? const <VehiculoModel>[];
        if (lista.isEmpty) return const SizedBox.shrink();
        return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: FirebaseFirestore.instance
              .collection('usuarios')
              .doc(uid)
              .snapshots(),
          builder: (context, userSnap) {
            final principal =
                (userSnap.data?.data()?['vehiculo_principal_id'] ?? '')
                    .toString();
            final vehiculos = [...lista]
              ..sort((a, b) {
                final esA = a.patente == principal;
                final esB = b.patente == principal;
                if (esA == esB) return 0;
                return esA ? -1 : 1;
              });

            // Si no hay uno elegido (o ya no existe), se elige el primero.
            final existe = vehiculos.any((v) => v.patente == _selectedPatente);
            final elegida = existe ? _selectedPatente : vehiculos.first.patente;
            if (!existe &&
                userSnap.connectionState != ConnectionState.waiting) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (mounted && _selectedPatente != elegida) {
                  setState(() => _selectedPatente = elegida);
                }
              });
            }

            return AuditoriaSelectorVehiculo(
              vehiculos: vehiculos,
              patenteElegida: elegida,
              conIcono: conIcono,
              padding: conMargen
                  ? const EdgeInsets.fromLTRB(16, 4, 16, 8)
                  : const EdgeInsets.fromLTRB(0, 4, 0, 8),
              alElegir: (p) {
                if (p != _selectedPatente) setState(() => _selectedPatente = p);
              },
            );
          },
        );
      },
    );
  }

  Widget _buildFiltersBar() {
    final bool hasActiveFilters =
        _selectedHighway != 'Todas' ||
        _selectedDatePreset != 'Todos';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.superficie.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        border: Border.all(color: Colors.transparent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Filtros de Reporte',
                style: TextStyle(
                  color: AppColors.texto,
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
              if (hasActiveFilters)
                GestureDetector(
                  onTap: _clearAllFilters,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primario.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Limpiar',
                      style: TextStyle(
                        color: AppColors.texto,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildFilterChip(
                  icon: Icons.calendar_today,
                  label:
                      _selectedDatePreset == 'Personalizado' &&
                          _customDateRange != null
                      ? '${DateFormat('dd/MM').format(_customDateRange!.start)} - ${DateFormat('dd/MM').format(_customDateRange!.end)}'
                      : 'Fecha: $_selectedDatePreset',
                  onTap: _showDateFilterSelector,
                ),
                const SizedBox(width: 8),
                _buildFilterChip(
                  icon: Icons.alt_route,
                  label: _selectedHighway == 'Todas'
                      ? 'Autopistas: Todas'
                      : _selectedHighway,
                  onTap: _showHighwaySelector,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
  }) {
    final bool isActive = !label.contains('Todos') && !label.contains('Todas');
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primario : AppColors.contenedorSuave,
          borderRadius: BorderRadius.circular(AppRadios.icono),
          border: Border.all(
            color: isActive ? Colors.transparent : Colors.transparent,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: isActive ? AppColors.sobrePrimario : AppColors.textoSecundario, size: 14),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: isActive ? AppColors.sobrePrimario : AppColors.texto,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.arrow_drop_down,
              color: isActive ? AppColors.textoSecundario : AppColors.textoSecundario,
              size: 14,
            ),
          ],
        ),
      ),
    );
  }

  void _showDateFilterSelector() {
    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Filtrar por Rango de Fechas',
                style: TextStyle(
                  color: AppColors.texto,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              ...['Todos', 'Hoy', 'Últimos 7 días', 'Este Mes'].map(
                (preset) => ListTile(
                  title: Text(
                    preset,
                    style: TextStyle(color: AppColors.texto, fontSize: 15),
                  ),
                  trailing: _selectedDatePreset == preset
                      ? Icon(Icons.check_circle, color: AppColors.primario)
                      : null,
                  onTap: () {
                    setState(() {
                      _selectedDatePreset = preset;
                      _customDateRange = null;
                    });
                    Navigator.pop(context);
                  },
                ),
              ),
              ListTile(
                leading: Icon(Icons.date_range, color: AppColors.primario),
                title: Text(
                  'Rango Personalizado...',
                  style: TextStyle(
                    color: AppColors.texto,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                trailing: _selectedDatePreset == 'Personalizado'
                    ? Icon(Icons.check_circle, color: AppColors.primario)
                    : null,
                onTap: () async {
                  Navigator.pop(context);
                  final picked = await showDateRangePicker(
                    context: context,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                    initialDateRange: _customDateRange,
                    builder: (context, child) {
                      return Theme(
                        data: ThemeData.light().copyWith(
                          colorScheme: ColorScheme.light(
                            primary: AppColors.primario,
                            onPrimary: AppColors.sobrePrimario,
                            surface: AppColors.superficie,
                            onSurface: AppColors.texto,
                          ),
                          scaffoldBackgroundColor: AppColors.fondo,
                          dialogTheme: DialogThemeData(
                            backgroundColor: AppColors.superficie,
                          ),
                          appBarTheme: AppBarTheme(
                            backgroundColor: AppColors.superficie,
                            iconTheme: IconThemeData(color: AppColors.texto),
                          ),
                        ),
                        child: Center(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadios.tarjeta),
                            child: Container(
                              constraints: const BoxConstraints(
                                maxWidth: 420,
                                maxHeight: 580,
                              ),
                              child: child!,
                            ),
                          ),
                        ),
                      );
                    },
                  );
                  if (picked != null) {
                    setState(() {
                      _selectedDatePreset = 'Personalizado';
                      _customDateRange = picked;
                    });
                  }
                },
              ),
            ],
          ),
        );
      },
    );
  }

  void _showHighwaySelector() {
    final highways = [
      'Todas',
      'Autopista Central',
      'Costanera Norte',
      'Vespucio Norte',
      'Vespucio Sur',
      'Vespucio Oriente (AVO)',
      'Ruta 68',
      'Ruta 78',
      'Autopista de Conexión',
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: AppColors.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Filtrar por Autopista Concesionada',
                style: TextStyle(
                  color: AppColors.texto,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: highways.length,
                  itemBuilder: (context, index) {
                    final h = highways[index];
                    return ListTile(
                      title: Text(
                        h == 'Todas' ? 'Todas las autopistas' : h,
                        style: TextStyle(color: AppColors.texto, fontSize: 15),
                      ),
                      trailing: _selectedHighway == h
                          ? Icon(Icons.check_circle, color: AppColors.primario)
                          : null,
                      onTap: () {
                        setState(() {
                          _selectedHighway = h;
                        });
                        Navigator.pop(context);
                      },
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildHighwayBreakdownCard(
    Map<String, double> costs,
    Map<String, int> counts,
    List<String> sortedKeys,
    double totalSpent,
  ) {
    if (costs.isEmpty) return const SizedBox.shrink();

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        boxShadow: AppSombras.tarjeta,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Consumo por Concesionaria',
                style: TextStyle(
                  color: AppColors.texto,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Icon(Icons.pie_chart_outline, color: AppColors.primario, size: 20),
            ],
          ),
          const SizedBox(height: 16),
          ...sortedKeys.map((hw) {
            final double cost = costs[hw] ?? 0.0;
            final int count = counts[hw] ?? 0;
            final double percentage = totalSpent > 0
                ? (cost / totalSpent)
                : 0.0;

            return Padding(
              padding: const EdgeInsets.only(bottom: 14.0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          hw,
                          style: TextStyle(
                            color: AppColors.texto,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        '\$${cost.toStringAsFixed(0)} CLP ($count peajes)',
                        style: TextStyle(
                          color: AppColors.textoSecundario,
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Stack(
                    children: [
                      Container(
                        height: 6,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: AppColors.contenedorSuave,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                      FractionallySizedBox(
                        widthFactor: percentage.clamp(0.0, 1.0),
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              colors: [
                                AppColors.primario,
                                AppColors.primario.withValues(alpha: 0.7),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(3),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTotalSpentCard(
    double total,
    int count,
    double progress,
    double limit,
    Color textMain,
    Color textMuted,
  ) {
    Color progressColor = AppColors.primario;
    if (progress >= 1.0) {
      progressColor = AppColors.error;
    } else if (progress >= 0.9) {
      progressColor = Colors.orangeAccent;
    } else if (progress >= 0.75) {
      progressColor = Colors.yellowAccent;
    } else if (progress >= 0.5) {
      progressColor = AppColors.exito;
    }

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.superficie, AppColors.fondo],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        border: Border.all(color: Colors.transparent),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Gasto Total Filtrado',
                style: TextStyle(
                  color: AppColors.textoSecundario,
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Icon(Icons.speed, color: progressColor, size: 20),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '\$${total.toStringAsFixed(0)}',
                style: TextStyle(
                  color: AppColors.texto,
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '/ \$${limit.toStringAsFixed(0)}',
                style: TextStyle(color: AppColors.textoSecundario, fontSize: 16),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ClipRRect(
            borderRadius: BorderRadius.circular(AppRadios.icono),
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: AppColors.contenedorSuave,
              color: progressColor,
              minHeight: 8,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Equivale al ${(progress * 100).round()}% del presupuesto total',
            style: TextStyle(
              color: progressColor.withValues(alpha: 0.9),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(Color textMuted) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.history_outlined,
            size: 64,
            color: AppColors.textoSecundario.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No hay viajes registrados aún',
            style: TextStyle(color: AppColors.textoSecundario),
          ),
        ],
      ),
    );
  }

  Widget _buildFilteredEmptyState(Color textMuted) {
    return Container(
      padding: const EdgeInsets.all(40),
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        boxShadow: AppSombras.tarjeta,
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.filter_list_off_outlined,
            size: 64,
            color: AppColors.textoSecundario.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'Ningún viaje coincide con los filtros aplicados.',
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 15,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Intenta cambiar la fecha, auto o autopista seleccionada en el menú superior.',
            style: TextStyle(color: AppColors.textoSecundario, fontSize: 13),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildTripCard(
    BuildContext context,
    TripHistory trip,
    Color surfaceColor,
    Color textMain,
    Color textMuted,
  ) {
    final dateFormat = DateFormat('dd/MM/yyyy HH:mm');

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.superficie,
        borderRadius: BorderRadius.circular(AppRadios.tarjeta),
        boxShadow: AppSombras.tarjeta,
      ),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          iconColor: AppColors.textoSecundario,
          collapsedIconColor: AppColors.textoSecundario,
          title: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                dateFormat.format(trip.date),
                style: TextStyle(color: AppColors.texto, fontSize: 14),
              ),
              Text(
                '\$${trip.totalCost.toStringAsFixed(0)}',
                style: TextStyle(
                  color: AppColors.exito,
                  fontWeight: FontWeight.bold,
                  fontSize: 18,
                ),
              ),
            ],
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${trip.distanceKm.toStringAsFixed(1)} km • ${trip.tolls.length} pórticos',
                style: TextStyle(color: AppColors.textoSecundario, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.directions_car_filled, color: AppColors.textoSecundario, size: 12),
                  const SizedBox(width: 4),
                  Text(
                    trip.vehicleName,
                    style: TextStyle(
                      color: AppColors.textoSecundario.withValues(alpha: 0.8),
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ],
          ),
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.sombra,
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(20),
                  bottomRight: Radius.circular(20),
                ),
              ),
              child: Column(
                children: [
                  ...trip.tolls.map((toll) {
                    final hw = _classifyHighway(toll.name);
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8.0),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  toll.name,
                                  style: TextStyle(
                                    color: AppColors.texto,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: AppColors.primario.withValues(
                                          alpha: 0.15,
                                        ),
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                      child: Text(
                                        hw,
                                        style: TextStyle(
                                          color: AppColors.primario.withValues(
                                            alpha: 0.8,
                                          ),
                                          fontSize: 9,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      DateFormat(
                                        'HH:mm',
                                      ).format(toll.timestamp),
                                      style: TextStyle(
                                        color: AppColors.textoSecundario,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          Text(
                            '\$${toll.cost.toStringAsFixed(0)}',
                            style: TextStyle(
                              color: AppColors.texto.withValues(alpha: 0.8),
                              fontSize: 13,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

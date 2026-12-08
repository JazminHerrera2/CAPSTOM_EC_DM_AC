import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../data/models/documento_vehicular_model.dart';
import '../../data/models/vehiculo_model.dart';
import '../../data/services/vehiculo_service.dart';
import 'documentos_vehiculo_seccion.dart';
import 'foto_vehiculo.dart';
import 'registrar_editar_vehiculo_screen.dart';
import 'package:tag_ok/theme/app_colors.dart';
import 'package:tag_ok/theme/app_estilos.dart';

/// Detalle de un vehículo. Escucha el documento en Firestore para reflejar al
/// instante los cambios (por ejemplo, el kilometraje tras editarlo); mientras
/// carga, o si el documento ya no existe, usa el [vehiculo] recibido.
class DetalleVehiculoScreen extends StatelessWidget {
  final VehiculoModel vehiculo;

  const DetalleVehiculoScreen({
    super.key,
    required this.vehiculo,
  });

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance
          .collection('vehiculos')
          .doc(vehiculo.id)
          .snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data;
        final actual = data != null && data.exists
            ? VehiculoModel.fromJson(data.data()!, data.id)
            : vehiculo;

        return _DetalleVehiculoVista(vehiculo: actual);
      },
    );
  }
}

class _DetalleVehiculoVista extends StatelessWidget {
  final VehiculoModel vehiculo;

  const _DetalleVehiculoVista({
    required this.vehiculo,
  });


  // ------------------------------------------------------------
  // IMAGEN SEGÚN TIPO DE VEHÍCULO
  // ------------------------------------------------------------

  String _imagenVehiculo() {
    final tipo =
        (vehiculo.tipoVehiculo ?? '').toUpperCase().trim();

    if (tipo == 'MOTO') {
      return 'assets/imagenes/vehiculos/moto.png';
    }

    if (tipo == 'CAMIONETA' ||
        tipo == 'CAMION' ||
        tipo == 'CAMIÓN') {
      return 'assets/imagenes/vehiculos/camion.png';
    }

    return 'assets/imagenes/vehiculos/auto.png';
  }

  String _nombreTipo() {
    final tipo =
        (vehiculo.tipoVehiculo ?? '').toUpperCase().trim();

    if (tipo == 'MOTO') return 'Moto';

    if (tipo == 'CAMIONETA' ||
        tipo == 'CAMION' ||
        tipo == 'CAMIÓN') {
      return 'Camión';
    }

    return 'Auto';
  }

  // ------------------------------------------------------------
  // ESTADOS
  // ------------------------------------------------------------

  Color _colorEstado(String estado) {
    switch (estado) {
      case 'Atención requerida':
        return AppColors.error;

      case 'Próximo vencimiento':
        return AppColors.alerta;

      case 'Todo al día':
        return AppColors.exito;

      default:
        return AppColors.textoSecundario;
    }
  }

  IconData _iconoEstado(String estado) {
    switch (estado) {
      case 'Atención requerida':
        return Icons.error_outline;

      case 'Próximo vencimiento':
        return Icons.schedule_outlined;

      case 'Todo al día':
        return Icons.check_circle_outline;

      default:
        return Icons.info_outline;
    }
  }

  @override
  Widget build(BuildContext context) {
    final alias =
        vehiculo.alias?.trim().isNotEmpty == true
            ? vehiculo.alias!.trim()
            : '${vehiculo.marca ?? ''} ${vehiculo.modelo ?? ''}'.trim();

    final nombrePrincipal =
        alias.isEmpty ? vehiculo.patente : alias;

    final marcaModelo =
        '${vehiculo.marca ?? ''} ${vehiculo.modelo ?? ''}'.trim();

    return Scaffold(
      backgroundColor: AppColors.fondo,

      // ----------------------------------------------------------
      // APP BAR
      // ----------------------------------------------------------

      appBar: AppBar(
        backgroundColor: AppColors.fondo,
        elevation: 0,
        scrolledUnderElevation: 0,
        iconTheme: IconThemeData(
          color: AppColors.texto,
        ),
        title: Text(
          'Detalle de vehículo',
          style: TextStyle(
            color: AppColors.texto,
            fontSize: 20,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),

      // ----------------------------------------------------------
      // DOCUMENTOS
      // ----------------------------------------------------------

      body: StreamBuilder<
          QuerySnapshot<Map<String, dynamic>>>(
        stream: FirebaseFirestore.instance
            .collection('documentos_vehiculares')
            .where(
              'uid',
              isEqualTo: FirebaseAuth.instance.currentUser?.uid ?? '',
            )
            .where(
              'vehiculo_id',
              isEqualTo: vehiculo.id,
            )
            .snapshots(),
        builder: (context, snapshot) {
          final documentos =
              (snapshot.data?.docs ?? [])
                  .map(
                    (d) =>
                        DocumentoVehicularModel.fromJson(
                      d.data(),
                      d.id,
                    ),
                  )
                  .toList();

          final estado =
              VehiculoModel.calcularEstadoGeneral(
            documentos
                .map((d) => d.fechaVencimiento)
                .toList(),
          );

          // SafeArea abajo: en Android la app se dibuja detrás de la barra de
          // navegación del sistema, y sin esto el último botón ("Eliminar
          // vehículo") quedaba tapado por ella.
          return SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                20,
                10,
                20,
                35,
              ),
              children: [
                // --------------------------------------------------
                // HERO VEHÍCULO
                // --------------------------------------------------
  
                Container(
                  width: double.infinity,
                  decoration: BoxDecoration(
                    color: AppColors.superficie,
                    borderRadius: BorderRadius.circular(AppRadios.tarjeta),
                    boxShadow: AppSombras.tarjeta,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: double.infinity,
                        height: 220,
                        clipBehavior: Clip.antiAlias,
                        decoration: BoxDecoration(
                          color: AppColors.superficie,
                          borderRadius: BorderRadius.vertical(
                            top: Radius.circular(22),
                          ),
                        ),
                        child: FotoVehiculo(
                          fotoPath: vehiculo.fotoPath,
                          assetPredeterminado: _imagenVehiculo(),
                          paddingPredeterminado:
                              const EdgeInsets.all(20),
                        ),
                      ),
  
                      Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Flexible(
                                  child: Text(
                                    nombrePrincipal,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: AppColors.texto,
                                      fontSize: 24,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ],
                            ),
  
                            if (marcaModelo.isNotEmpty &&
                                marcaModelo != nombrePrincipal) ...[
                              const SizedBox(height: 5),
                              Text(
                                marcaModelo,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: AppColors.textoSecundario,
                                  fontSize: 14,
                                ),
                              ),
                            ],

                            const SizedBox(height: 14),

                            // Datos principales: patente, año y kilometraje.
                            Wrap(
                              alignment: WrapAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                _chipDato(
                                  Icons.badge_outlined,
                                  vehiculo.patente,
                                ),
                                if (vehiculo.anio != null)
                                  _chipDato(
                                    Icons.calendar_today_outlined,
                                    '${vehiculo.anio}',
                                  ),
                                if (vehiculo.kilometrajeActual != null)
                                  _chipDato(
                                    Icons.speed,
                                    '${_conMiles(vehiculo.kilometrajeActual!)} km',
                                  ),
                              ],
                            ),

                            const SizedBox(height: 6),

                            // Abre la ficha completa (antes, el ícono "i").
                            TextButton(
                              onPressed: () => _mostrarInformacion(context),
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.primario,
                              ),
                              child: const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    'Ver ficha completa',
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  SizedBox(width: 4),
                                  Icon(Icons.chevron_right, size: 20),
                                ],
                              ),
                            ),

                            const SizedBox(height: 6),

                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: _colorEstado(estado)
                                    .withOpacity(0.10),
                                borderRadius:
                                    BorderRadius.circular(AppRadios.control),
                                border: Border.all(
                                  color: _colorEstado(estado)
                                      .withOpacity(0.45),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    _iconoEstado(estado),
                                    color:
                                        _colorEstado(estado),
                                    size: 19,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    estado,
                                    style: TextStyle(
                                      color:
                                          _colorEstado(estado),
                                      fontWeight:
                                          FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
  
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
  
                const SizedBox(height: 28),
  
                // --------------------------------------------------
                // DOCUMENTOS
                // --------------------------------------------------
  
                Text(
                  'Documentos',
                  style: TextStyle(
                    color: AppColors.texto,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                  ),
                ),
  
                const SizedBox(height: 14),
  
                // Mismas tarjetas que la pantalla Documentos: nombre, estado,
                // vencimiento y "Actualizar". Al tocar una se abre su detalle.
                DocumentosVehiculoSeccion(
                  vehiculoId: vehiculo.id,
                  patenteVehiculo: vehiculo.patente,
                  documentos: documentos,
                  mostrarTitulo: false,
                  mostrarVehiculo: false,
                  mostrarBotonAgregar: true,
                ),
  
                const SizedBox(height: 28),
  
                // --------------------------------------------------
                // EDITAR VEHÍCULO
                // --------------------------------------------------
  
                SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            RegistrarEditarVehiculoScreen(vehiculo: vehiculo),
                      ),
                    ),
                    icon: const Icon(Icons.edit_outlined),
                    label: const Text('Editar vehículo'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primario,
                      side: BorderSide(
                        color: AppColors.primario.withValues(alpha: 0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadios.control),
                      ),
                    ),
                  ),
                ),
  
                const SizedBox(height: 12),
  
                // --------------------------------------------------
                // ELIMINAR VEHÍCULO
                // --------------------------------------------------
  
                SizedBox(
                  height: 50,
                  child: OutlinedButton.icon(
                    onPressed: () =>
                        _confirmarEliminar(context, nombrePrincipal),
                    icon: const Icon(Icons.delete_outline),
                    label: const Text('Eliminar vehículo'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.error,
                      side: BorderSide(
                        color: Colors.redAccent.withOpacity(0.6),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(AppRadios.control),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  // ------------------------------------------------------------
  // ELIMINAR
  // ------------------------------------------------------------

  Future<void> _confirmarEliminar(
    BuildContext context,
    String nombre,
  ) async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: AppColors.superficie,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadios.tarjeta),
          ),
          title: Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                color: AppColors.error,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  '¿Eliminar vehículo?',
                  style: TextStyle(color: AppColors.texto),
                ),
              ),
            ],
          ),
          content: Text(
            'Se eliminará "$nombre" junto con todos sus documentos y '
            'avisos de vencimiento. Esta acción no se puede deshacer.',
            style: TextStyle(
              color: AppColors.textoSecundario,
              height: 1.4,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              style: TextButton.styleFrom(
                foregroundColor: AppColors.error,
              ),
              child: const Text('Eliminar'),
            ),
          ],
        );
      },
    );

    if (confirmado != true || !context.mounted) return;

    // Bloquea la pantalla mientras se borra.
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const PopScope(
        canPop: false,
        child: Center(child: CircularProgressIndicator()),
      ),
    );

    try {
      await VehiculoService().eliminarVehiculo(vehiculo.id);

      navigator.pop(); // cierra el indicador de carga
      navigator.pop(); // vuelve a Mi Vehículo
      messenger.showSnackBar(
        const SnackBar(content: Text('Vehículo eliminado.')),
      );
    } catch (e) {
      debugPrint('No se pudo eliminar el vehículo ${vehiculo.id}: $e');
      navigator.pop(); // cierra el indicador de carga
      messenger.showSnackBar(
        const SnackBar(
          content: Text(
            'No se pudo eliminar el vehículo. Intenta nuevamente.',
          ),
        ),
      );
    }
  }

  /// 160000 -> "160.000"
  String _conMiles(int valor) => valor.toString().replaceAllMapped(
        RegExp(r'\B(?=(\d{3})+(?!\d))'),
        (_) => '.',
      );

  bool _tieneValor(String? valor) =>
      valor != null && valor.trim().isNotEmpty;

  /// Pastilla con un dato del vehículo (patente, año, kilometraje).
  Widget _chipDato(IconData icono, String texto) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.fondo,
        borderRadius: BorderRadius.circular(AppRadios.pildora),
        border: Border.all(color: AppColors.borde),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icono, size: 15, color: AppColors.textoSecundario),
          const SizedBox(width: 6),
          Text(
            texto,
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------
  // INFORMACIÓN ADICIONAL
  // ------------------------------------------------------------

  /// Ficha del vehículo, en una hoja que sube desde abajo: la patente como
  /// placa, los datos principales en tarjetas (año, kilometraje, combustible y
  /// tipo) y, al final, marca y modelo. Solo se muestran los datos que existen.
  void _mostrarInformacion(BuildContext context) {
    final alias = (vehiculo.alias ?? '').trim();
    final titulo = alias.isEmpty ? vehiculo.patente : alias;

    final tarjetas = <Widget>[
      if (vehiculo.anio != null)
        _tarjetaDato(Icons.calendar_today_outlined, 'Año', '${vehiculo.anio}'),
      if (vehiculo.kilometrajeActual != null)
        _tarjetaDato(
          Icons.speed_outlined,
          'Kilometraje',
          '${_conMiles(vehiculo.kilometrajeActual!)} km',
        ),
      if (_tieneValor(vehiculo.tipoCombustible))
        _tarjetaDato(
          Icons.local_gas_station_outlined,
          'Combustible',
          vehiculo.tipoCombustible!,
        ),
      _tarjetaDato(Icons.directions_car_outlined, 'Tipo', _nombreTipo()),
    ];

    final filas = <Widget>[
      if (_tieneValor(vehiculo.marca)) _filaInformacion('Marca', vehiculo.marca!),
      if (_tieneValor(vehiculo.modelo))
        _filaInformacion('Modelo', vehiculo.modelo!),
    ];

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.superficie,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(AppRadios.tarjeta),
        ),
      ),
      builder: (hojaContext) {
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Encabezado: nombre del vehículo y botón para cerrar.
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            titulo,
                            style: TextStyle(
                              color: AppColors.texto,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Ficha del vehículo',
                            style: TextStyle(
                              color: AppColors.textoSecundario,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'Cerrar',
                      onPressed: () => Navigator.pop(hojaContext),
                      style: IconButton.styleFrom(
                        backgroundColor: AppColors.contenedorSuave,
                      ),
                      icon: Icon(Icons.close, color: AppColors.texto),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Patente, dibujada como placa.
                Center(child: _placaPatente(vehiculo.patente)),
                const SizedBox(height: 6),
                Text(
                  'Patente',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textoSecundario,
                    fontSize: 12,
                  ),
                ),
                const SizedBox(height: 18),

                // Tarjetas de a dos por fila.
                for (var i = 0; i < tarjetas.length; i += 2) ...[
                  if (i > 0) const SizedBox(height: 12),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: tarjetas[i]),
                        const SizedBox(width: 12),
                        Expanded(
                          child: i + 1 < tarjetas.length
                              ? tarjetas[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ),
                  ),
                ],

                // Marca y modelo, en una lista.
                if (filas.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: AppColors.contenedorSuave,
                      borderRadius: BorderRadius.circular(AppRadios.control),
                    ),
                    child: Column(
                      children: [
                        for (var i = 0; i < filas.length; i++) ...[
                          if (i > 0)
                            Divider(height: 1, color: AppColors.borde),
                          filas[i],
                        ],
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  /// Patente con el aspecto de una placa chilena: fondo blanco, "CHILE"
  /// arriba y los caracteres de a pares separados por un punto (BF·WH·37).
  Widget _placaPatente(String patente) {
    final p = patente.trim().toUpperCase();
    final texto = p.length == 6
        ? '${p.substring(0, 2)}·${p.substring(2, 4)}·${p.substring(4)}'
        : p;
    return Container(
      padding: const EdgeInsets.fromLTRB(22, 4, 22, 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.black87, width: 2),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'CHILE',
            style: TextStyle(
              color: Colors.black87,
              fontSize: 9,
              fontWeight: FontWeight.w700,
              letterSpacing: 2,
            ),
          ),
          Text(
            texto,
            style: const TextStyle(
              color: Colors.black,
              fontSize: 30,
              fontWeight: FontWeight.w800,
              letterSpacing: 2,
              fontFamily: 'monospace',
            ),
          ),
        ],
      ),
    );
  }

  /// Tarjeta de un dato de la ficha: ícono, etiqueta y valor.
  Widget _tarjetaDato(IconData icono, String etiqueta, String valor) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.contenedorSuave,
        borderRadius: BorderRadius.circular(AppRadios.control),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: AppColors.primario.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icono, color: AppColors.primario, size: 18),
          ),
          const SizedBox(height: 14),
          Text(
            etiqueta,
            style: TextStyle(color: AppColors.textoSecundario, fontSize: 12),
          ),
          const SizedBox(height: 2),
          Text(
            valor,
            style: TextStyle(
              color: AppColors.texto,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _filaInformacion(String etiqueta, String valor) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 14),
      child: Row(
        children: [
          Text(
            etiqueta,
            style: TextStyle(color: AppColors.textoSecundario, fontSize: 13),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              valor,
              textAlign: TextAlign.end,
              style: TextStyle(
                color: AppColors.texto,
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

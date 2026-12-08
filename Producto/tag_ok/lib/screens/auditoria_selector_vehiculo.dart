import 'package:flutter/material.dart';
import 'package:tag_ok/theme/app_colors.dart';
import 'package:tag_ok/theme/app_estilos.dart';

import '../data/models/vehiculo_model.dart';

/// Selector de vehículo de Auditoría, igual al de Mantenciones, Combustible y
/// Estacionamientos: una fila de botones con el alias de cada vehículo, o su
/// patente si no tiene alias (centrados; desplazables hacia el lado si son muchos). Siempre hay un
/// vehículo elegido: no existe la opción "Todos".
class AuditoriaSelectorVehiculo extends StatelessWidget {
  final List<VehiculoModel> vehiculos;
  final String? patenteElegida;
  final ValueChanged<String> alElegir;

  /// Margen de la fila. Por defecto el mismo de los filtros de las demás
  /// pantallas; se puede achicar si el contenedor ya tiene su propio margen.
  final EdgeInsets padding;

  /// Botones con el ícono de un auto sobre el nombre (Paso 2 de la auditoría
  /// de boletas, que va dentro de una tarjeta).
  final bool conIcono;

  const AuditoriaSelectorVehiculo({
    super.key,
    required this.vehiculos,
    required this.patenteElegida,
    required this.alElegir,
    this.padding = const EdgeInsets.fromLTRB(16, 4, 16, 8),
    this.conIcono = false,
  });

  @override
  Widget build(BuildContext context) {
    // Centrados cuando caben; si son muchos, se desplazan hacia el lado.
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: padding,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: c.maxWidth - padding.horizontal,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < vehiculos.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                _boton(vehiculos[i]),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _boton(VehiculoModel v) {
    final patente = v.patente;
    final activo = patenteElegida == patente;
    // Se muestra el alias que le puso el usuario; si no tiene, la patente.
    final alias = (v.alias ?? '').trim();
    final nombre = alias.isNotEmpty ? alias : patente;
    final colorTexto =
        activo ? AppColors.sobrePrimario : AppColors.textoSecundario;
    final texto = Text(
      nombre,
      maxLines: 1,
      softWrap: false,
      style: TextStyle(
        color: colorTexto,
        fontSize: conIcono ? 11 : 13,
        fontWeight: FontWeight.w700,
      ),
    );
    // Dentro de una tarjeta, el botón inactivo usa el color de fondo para
    // distinguirse de ella.
    final colorInactivo = conIcono ? AppColors.fondo : AppColors.superficie;
    return InkWell(
      borderRadius: BorderRadius.circular(
        conIcono ? AppRadios.icono : AppRadios.tarjeta,
      ),
      onTap: () => alElegir(patente),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: conIcono
            ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: activo ? AppColors.primario : colorInactivo,
          borderRadius: BorderRadius.circular(
            conIcono ? AppRadios.icono : AppRadios.tarjeta,
          ),
        ),
        child: conIcono
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.directions_car, size: 24, color: colorTexto),
                  const SizedBox(height: 2),
                  texto,
                ],
              )
            : texto,
      ),
    );
  }
}

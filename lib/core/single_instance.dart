import 'dart:io';

/// Garantiza que solo se ejecute una instancia de la aplicación.
///
/// Reserva un puerto de loopback local: la primera instancia lo ocupa y las
/// siguientes no lo consiguen, evitando que dos procesos abran a la vez la
/// misma base de datos y la corrompan.
class SingleInstance {
  SingleInstance._();
  static final SingleInstance instance = SingleInstance._();

  /// Puerto de loopback poco habitual, reservado para esta aplicación.
  static const _port = 47823;

  ServerSocket? _server;

  /// Intenta reservar la instancia. Devuelve `true` si esta es la única.
  Future<bool> acquire() async {
    try {
      final server = await ServerSocket.bind(
        InternetAddress.loopbackIPv4,
        _port,
        shared: false,
      );
      _server = server;
      // Se aceptan y descartan los sondeos de otras instancias.
      server.listen((socket) => socket.destroy());
      return true;
    } on SocketException {
      return false;
    }
  }

  /// Libera el puerto (al cerrar la aplicación).
  Future<void> release() async {
    await _server?.close();
    _server = null;
  }
}

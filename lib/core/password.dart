import 'dart:convert';

import 'package:crypto/crypto.dart';

/// Genera el hash SHA-256 de una contraseña de usuario.
String hashPassword(String password) =>
    sha256.convert(utf8.encode(password)).toString();

import 'package:shared_preferences/shared_preferences.dart';


class TokenStorage {
  TokenStorage._();

  static const _chaveToken = 'quero_delivery_token';
  static const _chavePerfil = 'quero_delivery_perfil';

  static Future<void> salvarToken(String token) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chaveToken, token);
  }

  static Future<String?> obterToken() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_chaveToken);
  }

  static Future<bool> temToken() async {
    final token = await obterToken();
    return token != null && token.isNotEmpty;
  }

  static Future<void> limparToken() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chaveToken);
    await prefs.remove(_chavePerfil);
  }

  /// Perfil do usuário logado (3 = cliente, 4 = entregador), vindo do /login.
  static Future<void> salvarPerfil(int idPerfil) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_chavePerfil, idPerfil);
  }

  static Future<int?> obterPerfil() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_chavePerfil);
  }
}

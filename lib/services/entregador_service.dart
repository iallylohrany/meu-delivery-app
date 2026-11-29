import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/entrega.dart';
import '../models/oferta.dart';
import 'token_storage.dart';

class EntregadorException implements Exception {
  final String mensagem;
  final bool semConexao;
  final bool ofertaIndisponivel;

  EntregadorException(
    this.mensagem, {
    this.semConexao = false,
    this.ofertaIndisponivel = false,
  });

  @override
  String toString() => mensagem;
}

/// Lado do entregador, falando com a API real (todas as rotas pedem token).
class EntregadorService {
  EntregadorService._();

  static const _chaveOnline = 'meu_delivery_entregador_online';

  static Future<Map<String, String>> _cabecalhos() async {
    final token = await TokenStorage.obterToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Never _erroConexao() {
    throw EntregadorException(
      'Não foi possível conectar. Verifique sua conexão.',
      semConexao: true,
    );
  }

  static String _mensagemDoCorpo(http.Response resposta, String padrao) {
    try {
      final corpo = jsonDecode(resposta.body);
      if (corpo is Map && corpo['mensagem'] is String) {
        return corpo['mensagem'] as String;
      }
    } catch (_) {}
    return padrao;
  }

  static Future<http.Response> _enviar(
    String metodo,
    String caminho, {
    Map<String, dynamic>? corpo,
  }) async {
    final uri = Uri.parse('${AppConfig.apiBaseUrl}$caminho');
    final cab = await _cabecalhos();
    final texto = corpo == null ? null : jsonEncode(corpo);
    try {
      final f = switch (metodo) {
        'GET' => http.get(uri, headers: cab),
        'PATCH' => http.patch(uri, headers: cab, body: texto),
        _ => throw ArgumentError(metodo),
      };
      return await f.timeout(AppConfig.apiTimeout);
    } catch (_) {
      _erroConexao();
    }
  }

  static Future<dynamic> _chamar(
    String metodo,
    String caminho, {
    Map<String, dynamic>? corpo,
    required String mensagemPadrao,
    bool ofertaIndisponivelEm400 = false,
  }) async {
    final resposta = await _enviar(metodo, caminho, corpo: corpo);
    if (resposta.statusCode == 401) {
      await TokenStorage.limparToken();
      throw EntregadorException('Sua sessão expirou. Entre novamente.');
    }
    if (resposta.statusCode != 200 && resposta.statusCode != 201) {
      throw EntregadorException(
        _mensagemDoCorpo(resposta, mensagemPadrao),
        ofertaIndisponivel: ofertaIndisponivelEm400 &&
            const [400, 403, 404, 409, 410].contains(resposta.statusCode),
      );
    }
    if (resposta.body.isEmpty) return <String, dynamic>{};
    return jsonDecode(resposta.body);
  }

  // ------------------------------------------------------- disponibilidade

  /// A API não deixa LER se o entregador está online (só gravar), então o
  /// app lembra o último valor enviado neste aparelho.
  static Future<bool> buscarDisponibilidade() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_chaveOnline) ?? false;
  }

  static Future<bool> definirDisponibilidade(bool online) async {
    await _chamar(
      'PATCH',
      '/entregador/status',
      corpo: {'online': online},
      mensagemPadrao: 'Não foi possível alterar sua situação.',
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_chaveOnline, online);
    return online;
  }

  // ---------------------------------------------------------------- ofertas

  static Future<RespostaOferta> buscarOferta({String? atualId}) async {
    final corpo = await _chamar(
      'GET',
      '/entregador/ofertas',
      mensagemPadrao: 'Não foi possível buscar ofertas.',
    );
    final lista = corpo is Map
        ? (corpo['ofertas'] as List? ?? [])
        : (corpo is List ? corpo : []);
    final ofertas = lista
        .map((e) => OfertaEntrega.daApi((e as Map).cast<String, dynamic>()))
        .toList();

    if (atualId != null && !ofertas.any((o) => o.id == atualId)) {
      // A oferta que estava na tela sumiu (venceu ou foi para outro).
      return RespostaOferta(
        oferta: ofertas.isEmpty ? null : ofertas.first,
        mensagemEncerrada: 'Esta oferta não está mais disponível.',
      );
    }
    return RespostaOferta(
      oferta: ofertas.isEmpty
          ? null
          : (atualId == null
              ? ofertas.first
              : ofertas.firstWhere((o) => o.id == atualId)),
      mensagemEncerrada: null,
    );
  }

  static Future<Entrega> aceitar(String ofertaId) async {
    final resposta = await _chamar(
      'PATCH',
      '/ofertas/$ofertaId/aceitar',
      mensagemPadrao: 'Não foi possível aceitar a oferta.',
      ofertaIndisponivelEm400: true,
    );
    // A resposta do aceite não traz a entrega completa: busca a atual.
    final idPedido = resposta is Map
        ? (resposta['id_pedido'] ?? (resposta['pedido'] as Map?)?['id_pedido'])
        : null;
    final ativas = await listarAtivas();
    if (ativas.isEmpty) {
      throw EntregadorException('Oferta aceita, mas a entrega não foi encontrada.');
    }
    if (idPedido != null) {
      for (final e in ativas) {
        if (e.id == '$idPedido') return e;
      }
    }
    return ativas.last;
  }

  static Future<void> recusar(String ofertaId) async {
    await _chamar(
      'PATCH',
      '/ofertas/$ofertaId/recusar',
      mensagemPadrao: 'Não foi possível recusar a oferta.',
      ofertaIndisponivelEm400: true,
    );
  }

  // ---------------------------------------------------------------- entregas

  static Future<List<Entrega>> listarAtivas() async {
    final corpo = await _chamar(
      'GET',
      '/entregador/entrega-atual',
      mensagemPadrao: 'Não foi possível carregar sua entrega.',
    );
    final lista = corpo is Map
        ? (corpo['pedidos'] as List? ?? [])
        : (corpo is List ? corpo : []);
    return lista
        .map((e) => Entrega.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
  }

  static Future<Entrega> buscarEntrega(String entregaId) async {
    for (final e in await listarAtivas()) {
      if (e.id == entregaId) return e;
    }
    // Já saiu das ativas (entregue ou insucesso): mantém o que sabemos.
    throw EntregadorException('Esta entrega não está mais ativa.');
  }

  /// Depois da ação a entrega pode sair das ativas: monta o resultado.
  static Future<Entrega> _aposAcao(String entregaId, StatusEntrega esperado,
      {String? motivo}) async {
    try {
      final e = await buscarEntrega(entregaId);
      return e;
    } on EntregadorException {
      return Entrega(
        id: entregaId,
        pedidoId: entregaId,
        lojaNome: '',
        origem: '',
        destino: '',
        pontoReferencia: '',
        itens: const [],
        distanciaKm: 0,
        valor: 0,
        status: esperado,
        motivoInsucesso: motivo,
        finalizadaEm: DateTime.now(),
      );
    }
  }

  static Future<Entrega> confirmarColeta(String entregaId) async {
    await _chamar(
      'PATCH',
      '/pedidos/$entregaId/coleta',
      mensagemPadrao: 'Não foi possível confirmar a coleta.',
    );
    return _aposAcao(entregaId, StatusEntrega.aCaminho);
  }

  static Future<Entrega> confirmarEntrega(String entregaId) async {
    await _chamar(
      'PATCH',
      '/pedidos/$entregaId/status',
      corpo: {'status': 'entregue'},
      mensagemPadrao: 'Não foi possível confirmar a entrega.',
    );
    return _aposAcao(entregaId, StatusEntrega.entregue);
  }

  static Future<Entrega> registrarInsucesso(
      String entregaId, String motivo) async {
    // A tela manda o código do motivo; a API guarda o texto.
    final rotulo = MotivoInsucesso.lista
        .where((m) => m.codigo == motivo)
        .map((m) => m.rotulo)
        .firstOrNull;
    final texto = rotulo ?? motivo;
    await _chamar(
      'PATCH',
      '/pedidos/$entregaId/status',
      corpo: {'status': 'nao_entregue', 'motivo': texto},
      mensagemPadrao: 'Não foi possível registrar o insucesso.',
    );
    return _aposAcao(entregaId, StatusEntrega.insucesso, motivo: texto);
  }

  static Future<GanhosDoDia> buscarGanhos() async {
    final corpo = await _chamar(
      'GET',
      '/entregador/ganhos',
      mensagemPadrao: 'Não foi possível carregar seus ganhos.',
    );
    return GanhosDoDia.fromJson((corpo as Map).cast<String, dynamic>());
  }
}

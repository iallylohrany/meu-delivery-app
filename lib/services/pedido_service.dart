import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/app_config.dart';
import '../models/avaliacao.dart';
import '../models/pedido.dart';
import 'carrinho_service.dart';
import 'loja_service.dart';
import 'token_storage.dart';

class PedidoException implements Exception {
  
  final String mensagem;
  final bool tokenInvalido;


  final bool semConexao;

 
  final bool conflito;

  PedidoException(
    this.mensagem, {
    this.tokenInvalido = false,
    this.semConexao = false,
    this.conflito = false,
  });

  @override
  String toString() => mensagem;
}


class PedidoConflitoLojaException implements Exception {
  final String lojaAtualNome;

  PedidoConflitoLojaException(this.lojaAtualNome);
}

class PedidoService {
  PedidoService._();

  static Future<Map<String, String>> _cabecalhos() async {
    final token = await TokenStorage.obterToken();
    return {
      'Content-Type': 'application/json',
      if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
    };
  }

  static Never _erroConexao() {
    throw PedidoException(
      'Não foi possível conectar. Verifique sua conexão.',
      semConexao: true,
    );
  }

  static Future<void> _tratarStatus(http.Response resposta) async {
    if (resposta.statusCode == 401) {
      await TokenStorage.limparToken();
      throw PedidoException('Sua sessão expirou.', tokenInvalido: true);
    }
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


  static Uri _uri(String caminho) =>
      Uri.parse('${AppConfig.apiBaseUrl}$caminho');

  static Future<http.Response> _enviar(
    String metodo,
    String caminho, {
    Object? corpo,
  }) async {
    final cab = await _cabecalhos();
    final uri = _uri(caminho);
    final texto = corpo == null ? null : jsonEncode(corpo);
    try {
      final f = switch (metodo) {
        'GET' => http.get(uri, headers: cab),
        'POST' => http.post(uri, headers: cab, body: texto),
        'PATCH' => http.patch(uri, headers: cab, body: texto),
        _ => throw ArgumentError(metodo),
      };
      return await f.timeout(AppConfig.apiTimeout);
    } catch (_) {
      _erroConexao();
    }
  }

  static double _dbl(dynamic v) =>
      v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  static Map<String, dynamic> _mapa(String corpo, [String? chave]) {
    final c = jsonDecode(corpo);
    if (c is Map<String, dynamic>) {
      if (chave != null && c[chave] is Map) {
        return (c[chave] as Map).cast<String, dynamic>();
      }
      return c;
    }
    return {};
  }

  /// Calcula a taxa pelo endereço (`POST /entrega/validar`).
  /// Fora da área devolve `dentroDaArea: false` com a mensagem da API.
  static Future<PreviaPedido> previa(String enderecoId) async {
    final carrinho = await CarrinhoService.buscarCarrinho();
    final resposta = await _enviar('POST', '/entrega/validar', corpo: {
      'id_loja': int.tryParse(carrinho.lojaId ?? '') ?? carrinho.lojaId,
      'id_endereco': int.tryParse(enderecoId) ?? enderecoId,
    });
    await _tratarStatus(resposta);
    if (resposta.statusCode == 400) {
      return PreviaPedido(
        dentroDaArea: false,
        mensagem: _mensagemDoCorpo(resposta, 'Endereço fora da área de entrega.'),
        subtotal: carrinho.subtotal,
        taxaEntrega: 0,
        total: carrinho.subtotal,
      );
    }
    if (resposta.statusCode != 200) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'Não foi possível calcular a entrega.'),
      );
    }
    final dados = _mapa(resposta.body);
    final taxa = _dbl(dados['taxa_entrega']);
    return PreviaPedido(
      dentroDaArea: true,
      mensagem: dados['mensagem'] as String?,
      subtotal: carrinho.subtotal,
      taxaEntrega: taxa,
      total: carrinho.subtotal + taxa,
    );
  }

  static Future<Pedido> criar({
    required String enderecoId,
    required String formaPagamento,
    double? trocoPara,
  }) async {
    final carrinho = await CarrinhoService.buscarCarrinho();
    if (carrinho.estaVazio) {
      throw PedidoException('Seu carrinho está vazio.');
    }
    final resposta = await _enviar('POST', AppConfig.pedidosPath, corpo: {
      'id_loja': int.tryParse(carrinho.lojaId ?? '') ?? carrinho.lojaId,
      'id_endereco': int.tryParse(enderecoId) ?? enderecoId,
      'itens': await CarrinhoService.itensParaApi(),
      'forma_pagamento': formaPagamento,
      if (formaPagamento == 'dinheiro' && trocoPara != null) 'troco': trocoPara,
    });
    await _tratarStatus(resposta);
    if (resposta.statusCode != 200 && resposta.statusCode != 201) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'O pedido não pôde ser criado.'),
      );
    }
    await CarrinhoService.limpar();
    final dados = _mapa(resposta.body, 'pedido');
    return Pedido.fromJson({
      'nome_loja': carrinho.lojaNome,
      'id_loja': carrinho.lojaId,
      'forma_pagamento': formaPagamento,
      'troco': trocoPara,
      ...dados,
    });
  }

  /// Linhas cruas do histórico (`GET /cliente/pedidos`).
  static Future<List<Map<String, dynamic>>> _historico() async {
    final resposta = await _enviar('GET', '/cliente/pedidos');
    await _tratarStatus(resposta);
    if (resposta.statusCode != 200) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'Não foi possível carregar seus pedidos.'),
      );
    }
    final c = jsonDecode(resposta.body);
    final lista = c is List ? c : (c is Map ? c['pedidos'] as List? ?? [] : []);
    return lista.map((e) => (e as Map).cast<String, dynamic>()).toList();
  }

  /// Acompanhamento (`/pedidos/:id/acompanhamento`) + dados do histórico
  /// (itens, valores), porque o acompanhamento sozinho não traz os itens.
  static Future<Pedido> buscar(String pedidoId) async {
    final resposta =
        await _enviar('GET', '/pedidos/$pedidoId/acompanhamento');
    await _tratarStatus(resposta);
    if (resposta.statusCode != 200) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'Não foi possível carregar o pedido.'),
      );
    }
    final acompanhamento = _mapa(resposta.body);
    Map<String, dynamic> base = {};
    try {
      for (final h in await _historico()) {
        if ('${h['id_pedido'] ?? h['id']}' == pedidoId) base = h;
      }
    } on PedidoException {
      // sem o histórico ainda mostra o status
    }
    return Pedido.fromJson({
      ...base,
      ...acompanhamento,
      'id_pedido': pedidoId,
    });
  }

  static Future<List<Pedido>> listar() async {
    return (await _historico()).map(Pedido.fromJson).toList();
  }

  /// Só vale enquanto o pedido aguarda confirmação; a API exige o motivo.
  static Future<Pedido> cancelar(
    String pedidoId, {
    String motivo = 'Cancelado pelo cliente',
  }) async {
    final resposta = await _enviar(
      'PATCH',
      '/pedidos/$pedidoId/status',
      corpo: {'status': 'cancelado', 'motivo': motivo},
    );
    await _tratarStatus(resposta);
    if (resposta.statusCode != 200) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'Não foi possível cancelar o pedido.'),
      );
    }
    return buscar(pedidoId);
  }

  /// A API só devolve os itens com os preços de hoje e NÃO altera nada:
  /// o carrinho local é montado aqui.
  static Future<RepeticaoPedido> repetir(
    String pedidoId, {
    bool substituir = false,
  }) async {
    final resposta =
        await _enviar('POST', '/cliente/pedidos/$pedidoId/repetir');
    await _tratarStatus(resposta);
    if (resposta.statusCode != 200) {
      throw PedidoException(
        _mensagemDoCorpo(resposta, 'Não foi possível repetir o pedido.'),
      );
    }
    final dados = _mapa(resposta.body);

    // Loja do pedido (o histórico traz id e nome).
    Map<String, dynamic> origem = {};
    for (final h in await _historico()) {
      if ('${h['id_pedido'] ?? h['id']}' == pedidoId) origem = h;
    }
    final lojaId = '${origem['id_loja'] ?? ''}';
    final lojaNome = '${origem['nome_loja'] ?? ''}';

    final atual = await CarrinhoService.buscarCarrinho();
    if (!atual.estaVazio && atual.lojaId != lojaId && !substituir) {
      throw PedidoConflitoLojaException(atual.lojaNome ?? 'outra loja');
    }

    final cardapio = await LojaService.getCardapio(lojaId);
    final lojas = await LojaService.listarLojas();
    final lojaAberta = lojas.any((l) => l.id == lojaId && l.aberta);

    String nomeDe(Map m) =>
        '${m['produto'] ?? m['nome'] ?? m['nome_produto'] ?? 'Item'}';

    final indisponiveis = <ItemIndisponivel>[
      for (final i in (dados['itens_indisponiveis'] as List? ?? []))
        ItemIndisponivel(
          nome: nomeDe(i as Map),
          motivo: '${i['motivo'] ?? 'Indisponível no momento'}',
        ),
    ];

    var adicionados = 0;
    var primeiro = true;
    for (final bruto in (dados['itens_disponiveis'] as List? ?? [])) {
      final i = (bruto as Map).cast<String, dynamic>();
      final idProduto = '${i['id_produto'] ?? i['produto_id'] ?? ''}';
      final produto = cardapio
          .expand((c) => c.produtos)
          .where((p) => p.id == idProduto)
          .firstOrNull;
      if (produto == null || !produto.disponivel) {
        indisponiveis.add(ItemIndisponivel(
          nome: nomeDe(i),
          motivo: 'Não está mais no cardápio',
        ));
        continue;
      }
      final escolhidos = <Map<String, String>>[];
      for (final c in (i['complementos'] as List? ?? [])) {
        final idOpcao = c is Map
            ? '${c['id_complemento'] ?? c['id'] ?? ''}'
            : '$c';
        for (final g in produto.gruposComplemento) {
          if (g.opcoes.any((o) => o.id == idOpcao)) {
            escolhidos.add({'grupoId': g.id, 'opcaoId': idOpcao});
          }
        }
      }
      await CarrinhoService.adicionarItem(
        lojaId: lojaId,
        lojaNome: lojaNome,
        produtoId: produto.id,
        produto: produto,
        quantidade: _dbl(i['quantidade'] ?? 1).toInt(),
        complementos: escolhidos,
        observacao: '${i['observacao'] ?? ''}',
        substituir: primeiro && substituir,
      );
      primeiro = false;
      adicionados++;
    }

    return RepeticaoPedido(
      adicionados: adicionados,
      indisponiveis: indisponiveis,
      precosAlterados: const [],
      lojaAberta: lojaAberta,
      carrinho: await CarrinhoService.buscarCarrinho(),
    );
  }

  /// A API recebe uma avaliação por vez (`tipo`: loja ou entregador).
  static Future<Avaliacao> avaliar(
    String pedidoId, {
    required int notaLoja,
    int? notaEntregador,
    String comentario = '',
  }) async {
    Future<void> enviar(String tipo, int nota) async {
      final resposta = await _enviar(
        'POST',
        '/cliente/pedidos/$pedidoId/avaliacao',
        corpo: {
          'tipo': tipo,
          'nota': nota,
          if (comentario.isNotEmpty) 'comentario': comentario,
        },
      );
      await _tratarStatus(resposta);
      if (resposta.statusCode != 200 && resposta.statusCode != 201) {
        throw PedidoException(
          _mensagemDoCorpo(resposta, 'Não foi possível enviar a avaliação.'),
          conflito: resposta.statusCode == 409,
        );
      }
    }

    await enviar('loja', notaLoja);
    if (notaEntregador != null) await enviar('entregador', notaEntregador);
    return Avaliacao(
      notaLoja: notaLoja,
      notaEntregador: notaEntregador,
      comentario: comentario,
      criadaEm: DateTime.now(),
    );
  }
}

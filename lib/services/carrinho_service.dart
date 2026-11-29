import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../models/cardapio.dart';
import '../models/carrinho.dart';
import 'token_storage.dart';

class CarrinhoException implements Exception {
  final String mensagem;
  final bool tokenInvalido;

  CarrinhoException(this.mensagem, {this.tokenInvalido = false});

  @override
  String toString() => mensagem;
}

class CarrinhoConflitoLojaException implements Exception {
  final String lojaAtualNome;
  CarrinhoConflitoLojaException(this.lojaAtualNome);
}

/// A API NÃO guarda carrinho: `POST /carrinho` só calcula os valores.
/// Por isso o carrinho mora no aparelho (SharedPreferences) e este serviço
/// mantém a mesma interface que as telas já usavam.
class CarrinhoService {
  CarrinhoService._();

  static const _chave = 'meu_delivery_carrinho';

  // ---------------------------------------------------------------- local

  static Future<Map<String, dynamic>> _ler() async {
    final prefs = await SharedPreferences.getInstance();
    final texto = prefs.getString(_chave);
    if (texto == null) return {'itens': <dynamic>[]};
    try {
      return jsonDecode(texto) as Map<String, dynamic>;
    } catch (_) {
      return {'itens': <dynamic>[]};
    }
  }

  static Future<void> _gravar(Map<String, dynamic> dados) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_chave, jsonEncode(dados));
  }

  /// Esvazia o carrinho (usar depois de o pedido ser criado).
  static Future<void> limpar() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_chave);
  }

  static double _numero(dynamic v) =>
      v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  /// Monta o JSON que `Carrinho.fromJson` entende, calculando os preços.
  static Map<String, dynamic> _paraCarrinhoJson(Map<String, dynamic> d) {
    final itens = (d['itens'] as List? ?? []).map((bruto) {
      final i = bruto as Map<String, dynamic>;
      final produto = Produto.fromJson(i['produto'] as Map<String, dynamic>);
      final escolhidos = (i['complementos'] as List? ?? [])
          .map((c) => Map<String, String>.from(c as Map))
          .toList();
      final complementos = <Map<String, dynamic>>[];
      double extra = 0;
      for (final e in escolhidos) {
        for (final g in produto.gruposComplemento) {
          if (g.id != e['grupoId']) continue;
          for (final o in g.opcoes) {
            if (o.id == e['opcaoId']) {
              extra += o.preco;
              complementos.add({
                'grupoId': g.id,
                'opcaoId': o.id,
                'nome': o.nome,
                'preco': o.preco,
              });
            }
          }
        }
      }
      final qtd = (i['quantidade'] as num?)?.toInt() ?? 1;
      return {
        'id': i['id'],
        'produto': i['produto'],
        'quantidade': qtd,
        'observacao': i['observacao'] ?? '',
        'complementos': complementos,
        'precoItem': (produto.precoBase + extra) * qtd,
      };
    }).toList();
    final subtotal =
        itens.fold<double>(0, (s, i) => s + (i['precoItem'] as double));
    return {
      'lojaId': d['lojaId'],
      'lojaNome': d['lojaNome'],
      'itens': itens,
      'subtotal': subtotal,
      'taxaEntrega': 0.0, // só é conhecida no fechamento, pelo endereço
      'total': subtotal,
    };
  }

  static Future<Carrinho> buscarCarrinho() async {
    return Carrinho.fromJson(_paraCarrinhoJson(await _ler()));
  }

  static Future<Carrinho> adicionarItem({
    required String lojaId,
    required String produtoId,
    required int quantidade,
    required List<Map<String, String>> complementos,
    required String observacao,
    bool substituir = false,
    Produto? produto,
    String? lojaNome,
  }) async {
    if (produto == null) {
      throw CarrinhoException('Produto não informado.');
    }
    var d = await _ler();
    final lojaAtual = d['lojaId'] as String?;
    final temItens = (d['itens'] as List).isNotEmpty;
    if (temItens && lojaAtual != null && lojaAtual != lojaId) {
      if (!substituir) {
        throw CarrinhoConflitoLojaException(
            (d['lojaNome'] as String?) ?? 'outra loja');
      }
      d = {'itens': <dynamic>[]};
    }
    d['lojaId'] = lojaId;
    d['lojaNome'] = lojaNome ?? d['lojaNome'];
    (d['itens'] as List).add({
      'id': DateTime.now().microsecondsSinceEpoch.toString(),
      'produto': produto.toJson(),
      'quantidade': quantidade,
      'observacao': observacao,
      'complementos': complementos,
    });
    await _gravar(d);
    return buscarCarrinho();
  }

  static Future<Carrinho> atualizarItem({
    required String itemId,
    int? quantidade,
    List<Map<String, String>>? complementos,
    String? observacao,
  }) async {
    final d = await _ler();
    for (final bruto in d['itens'] as List) {
      final i = bruto as Map<String, dynamic>;
      if (i['id'].toString() != itemId) continue;
      if (quantidade != null) i['quantidade'] = quantidade;
      if (complementos != null) i['complementos'] = complementos;
      if (observacao != null) i['observacao'] = observacao;
    }
    await _gravar(d);
    return buscarCarrinho();
  }

  static Future<Carrinho> removerItem(String itemId) async {
    final d = await _ler();
    (d['itens'] as List).removeWhere((i) => i['id'].toString() == itemId);
    if ((d['itens'] as List).isEmpty) {
      await limpar();
    } else {
      await _gravar(d);
    }
    return buscarCarrinho();
  }

  // ------------------------------------------------------------------ API

  /// Corpo de itens no formato da API (`complementos` = lista de ids).
  static Future<List<Map<String, dynamic>>> itensParaApi() async {
    final d = await _ler();
    return (d['itens'] as List).map((bruto) {
      final i = bruto as Map<String, dynamic>;
      final produto = i['produto'] as Map<String, dynamic>;
      return {
        'id_produto': int.tryParse('${produto['id']}') ?? produto['id'],
        'quantidade': i['quantidade'],
        'observacao': i['observacao'] ?? '',
        'complementos': (i['complementos'] as List)
            .map((c) => int.tryParse('${(c as Map)['opcaoId']}') ?? c['opcaoId'])
            .toList(),
      };
    }).toList();
  }

  /// Confere os valores com o servidor (`POST /carrinho`, só calcula).
  /// Devolve o subtotal calculado pela API.
  static Future<double> conferirNaApi() async {
    final d = await _ler();
    final token = await TokenStorage.obterToken();
    http.Response resposta;
    try {
      resposta = await http
          .post(
            Uri.parse('${AppConfig.apiBaseUrl}${AppConfig.carrinhoPath}'),
            headers: {
              'Content-Type': 'application/json',
              if (token != null) 'Authorization': 'Bearer $token',
            },
            body: jsonEncode({
              'id_loja': int.tryParse('${d['lojaId']}') ?? d['lojaId'],
              'itens': await itensParaApi(),
            }),
          )
          .timeout(AppConfig.apiTimeout);
    } catch (_) {
      throw CarrinhoException('Não foi possível conectar. Verifique sua conexão.');
    }
    if (resposta.statusCode == 401) {
      await TokenStorage.limparToken();
      throw CarrinhoException('Sua sessão expirou.', tokenInvalido: true);
    }
    if (resposta.statusCode != 200) {
      var msg = 'Não foi possível conferir o carrinho.';
      try {
        final c = jsonDecode(resposta.body);
        if (c is Map && c['mensagem'] is String) msg = c['mensagem'] as String;
      } catch (_) {}
      throw CarrinhoException(msg);
    }
    final corpo = jsonDecode(resposta.body) as Map<String, dynamic>;
    return _numero(corpo['subtotal']);
  }
}

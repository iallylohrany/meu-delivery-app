import 'avaliacao.dart';
import 'carrinho.dart';
import 'endereco.dart';

/// A API manda números como texto ("25.00"); aceita os dois.
double _dbl(dynamic v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0);

/// Primeiro valor não nulo entre várias chaves possíveis (API × mock).
dynamic _pega(Map<String, dynamic> j, List<String> chaves) {
  for (final c in chaves) {
    if (j[c] != null) return j[c];
  }
  return null;
}

enum StatusPedido {
  aguardandoConfirmacao,
  emPreparo,
  pronto,
  despachado,
  aCaminho,
  entregue,
  recusado,
  cancelado,
  naoEntregue,
  desconhecido;

  static StatusPedido fromApi(String? valor) {
    switch (valor) {
      case 'aguardando_confirmacao':
        return StatusPedido.aguardandoConfirmacao;
      case 'em_preparo':
        return StatusPedido.emPreparo;
      case 'pronto':
        return StatusPedido.pronto;
      case 'despachado':
        return StatusPedido.despachado;
      case 'a_caminho':
        return StatusPedido.aCaminho;
      case 'entregue':
        return StatusPedido.entregue;
      case 'recusado':
        return StatusPedido.recusado;
      case 'cancelado':
        return StatusPedido.cancelado;
      case 'nao_entregue':
        return StatusPedido.naoEntregue;
      default:
        return StatusPedido.desconhecido;
    }
  }

  String get rotulo {
    switch (this) {
      case StatusPedido.aguardandoConfirmacao:
        return 'Aguardando confirmação';
      case StatusPedido.emPreparo:
        return 'Em preparo';
      case StatusPedido.pronto:
        return 'Pronto';
      case StatusPedido.despachado:
        return 'Entregador a caminho da loja';
      case StatusPedido.aCaminho:
        return 'A caminho';
      case StatusPedido.entregue:
        return 'Entregue';
      case StatusPedido.recusado:
        return 'Recusado';
      case StatusPedido.cancelado:
        return 'Cancelado';
      case StatusPedido.naoEntregue:
        return 'Não entregue';
      case StatusPedido.desconhecido:
        return 'Status desconhecido';
    }
  }


  bool get terminouComProblema =>
      this == StatusPedido.recusado ||
      this == StatusPedido.cancelado ||
      this == StatusPedido.naoEntregue;

  
  bool get ehFinal => this == StatusPedido.entregue || terminouComProblema;

 
  bool get podeCancelar => this == StatusPedido.aguardandoConfirmacao;
}

class ItemPedido {
  final String nome;
  final int quantidade;
  final String observacao;
  final List<String> complementos;
  final double precoItem;

  ItemPedido({
    required this.nome,
    required this.quantidade,
    required this.observacao,
    required this.complementos,
    required this.precoItem,
  });

  factory ItemPedido.fromJson(Map<String, dynamic> json) {
    return ItemPedido(
      nome: (_pega(json, ['nome', 'produto', 'nome_produto']) ?? '').toString(),
      quantidade: _dbl(json['quantidade'] ?? 1).toInt(),
      observacao: (json['observacao'] ?? '').toString(),
      complementos: (json['complementos'] as List? ?? [])
          .map((c) => c is Map
              ? (_pega(c.cast<String, dynamic>(), ['nome', 'complemento']) ?? '')
                  .toString()
              : c.toString())
          .toList(),
      precoItem: _dbl(_pega(json, [
            'precoItem',
            'preco_total',
            'subtotal',
            'valor_total',
          ]) ??
          (_dbl(json['preco_unitario'] ?? json['preco']) *
              _dbl(json['quantidade'] ?? 1))),
    );
  }
}

class PagamentoPedido {
 
  final String forma;
  final double? trocoPara;

  PagamentoPedido({required this.forma, this.trocoPara});

  factory PagamentoPedido.fromJson(Map<String, dynamic> json) {
    return PagamentoPedido(
      forma: json['forma'] as String? ?? '',
      trocoPara: (json['trocoPara'] as num?)?.toDouble(),
    );
  }

  static String rotuloDaForma(String forma) {
    switch (forma) {
      case 'dinheiro':
        return 'Dinheiro';
      case 'cartao_entrega':
        return 'Cartão na entrega';
      case 'pix':
        return 'Pix';
      default:
        return forma;
    }
  }

  String get rotulo => rotuloDaForma(forma);
}

class Pedido {
  final String id;
  final int numero;
  final String lojaId;
  final String lojaNome;
  final StatusPedido status;
  final List<ItemPedido> itens;

 
  final double subtotal;
  final double taxaEntrega;
  final double total;

  final Endereco endereco;
  final PagamentoPedido pagamento;

 
  final int? tempoEstimadoMin;

 
  final String? entregadorNome;


  final String? motivo;

  final DateTime? criadoEm;

 
  final Avaliacao? avaliacao;

  Pedido({
    required this.id,
    required this.numero,
    required this.lojaId,
    required this.lojaNome,
    required this.status,
    required this.itens,
    required this.subtotal,
    required this.taxaEntrega,
    required this.total,
    required this.endereco,
    required this.pagamento,
    required this.tempoEstimadoMin,
    required this.entregadorNome,
    required this.motivo,
    required this.criadoEm,
    required this.avaliacao,
  });

  factory Pedido.fromJson(Map<String, dynamic> json) {
    return Pedido(
      id: (_pega(json, ['id_pedido', 'id']) ?? '').toString(),
      numero: _dbl(_pega(json, ['numero', 'id_pedido', 'id']) ?? 0).toInt(),
      lojaId: (_pega(json, ['id_loja', 'lojaId']) ?? '').toString(),
      lojaNome: (_pega(json, ['nome_loja', 'lojaNome']) ?? '').toString(),
      status: StatusPedido.fromApi(json['status'] as String?),
      itens: (json['itens'] as List? ?? [])
          .map((i) => ItemPedido.fromJson(i as Map<String, dynamic>))
          .toList(),
      subtotal: _dbl(json['subtotal']),
      taxaEntrega: _dbl(_pega(json, ['taxa_entrega', 'taxaEntrega'])),
      total: _dbl(json['total']),
      endereco:
          Endereco.fromJson((json['endereco'] as Map?)?.cast<String, dynamic>() ?? {}),
      pagamento: json['pagamento'] is Map
          ? PagamentoPedido.fromJson(
              (json['pagamento'] as Map).cast<String, dynamic>(),
            )
          : PagamentoPedido(
              forma: (json['forma_pagamento'] ?? '').toString(),
              trocoPara: json['troco'] == null ? null : _dbl(json['troco']),
            ),
      tempoEstimadoMin: _pega(json, ['tempo_estimado', 'tempoEstimadoMin']) ==
              null
          ? null
          : _dbl(_pega(json, ['tempo_estimado', 'tempoEstimadoMin'])).toInt(),
      entregadorNome:
          _pega(json, ['nome_entregador', 'entregadorNome'])?.toString(),
      motivo: json['motivo']?.toString(),
      criadoEm: DateTime.tryParse(
              (_pega(json, ['data_pedido', 'criadoEm']) ?? '').toString())
          ?.toLocal(),
      avaliacao: json['avaliacao'] is Map
          ? Avaliacao.fromJson((json['avaliacao'] as Map).cast<String, dynamic>())
          : (json['avaliacao_loja'] != null
              ? Avaliacao(
                  notaLoja: _dbl(json['avaliacao_loja']).toInt(),
                  notaEntregador: json['avaliacao_entregador'] == null
                      ? null
                      : _dbl(json['avaliacao_entregador']).toInt(),
                  comentario: '',
                  criadaEm: null,
                )
              : null),
    );
  }
}


class PreviaPedido {
  final bool dentroDaArea;
  final String? mensagem;
  final double subtotal;
  final double taxaEntrega;
  final double total;

  PreviaPedido({
    required this.dentroDaArea,
    required this.mensagem,
    required this.subtotal,
    required this.taxaEntrega,
    required this.total,
  });

  factory PreviaPedido.fromJson(Map<String, dynamic> json) {
    return PreviaPedido(
      dentroDaArea: json['dentroDaArea'] as bool? ?? false,
      mensagem: json['mensagem'] as String?,
      subtotal: (json['subtotal'] as num? ?? 0.0).toDouble(),
      taxaEntrega: (json['taxaEntrega'] as num? ?? 0.0).toDouble(),
      total: (json['total'] as num? ?? 0.0).toDouble(),
    );
  }
}


class ItemIndisponivel {
  final String nome;
  final String motivo;

  ItemIndisponivel({required this.nome, required this.motivo});

  factory ItemIndisponivel.fromJson(Map<String, dynamic> json) {
    return ItemIndisponivel(
      nome: json['nome'] as String? ?? '',
      motivo: json['motivo'] as String? ?? '',
    );
  }
}


class PrecoAlterado {
  final String nome;
  final double de;
  final double para;

  PrecoAlterado({required this.nome, required this.de, required this.para});

  factory PrecoAlterado.fromJson(Map<String, dynamic> json) {
    return PrecoAlterado(
      nome: json['nome'] as String? ?? '',
      de: (json['de'] as num? ?? 0.0).toDouble(),
      para: (json['para'] as num? ?? 0.0).toDouble(),
    );
  }
}


class RepeticaoPedido {
  final int adicionados;
  final List<ItemIndisponivel> indisponiveis;
  final List<PrecoAlterado> precosAlterados;
  final bool lojaAberta;
  final Carrinho carrinho;

  RepeticaoPedido({
    required this.adicionados,
    required this.indisponiveis,
    required this.precosAlterados,
    required this.lojaAberta,
    required this.carrinho,
  });

  factory RepeticaoPedido.fromJson(Map<String, dynamic> json) {
    return RepeticaoPedido(
      adicionados: (json['adicionados'] as num?)?.toInt() ?? 0,
      indisponiveis: (json['indisponiveis'] as List? ?? [])
          .map((e) => ItemIndisponivel.fromJson(e as Map<String, dynamic>))
          .toList(),
      precosAlterados: (json['precosAlterados'] as List? ?? [])
          .map((e) => PrecoAlterado.fromJson(e as Map<String, dynamic>))
          .toList(),
      lojaAberta: json['lojaAberta'] as bool? ?? true,
      carrinho: Carrinho.fromJson(json['carrinho'] as Map<String, dynamic>),
    );
  }
}

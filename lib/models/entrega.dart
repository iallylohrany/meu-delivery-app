double _dbl(dynamic v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0);

dynamic _pega(Map<String, dynamic> j, List<String> chaves) {
  for (final c in chaves) {
    if (j[c] != null) return j[c];
  }
  return null;
}

enum StatusEntrega {
  indoParaLoja,
  aCaminho,
  entregue,
  insucesso,
  desconhecido;

  static StatusEntrega fromApi(String? valor) {
    switch (valor) {
      case 'despachado':
      case 'indo_para_loja':
        return StatusEntrega.indoParaLoja;
      case 'a_caminho':
        return StatusEntrega.aCaminho;
      case 'entregue':
        return StatusEntrega.entregue;
      case 'nao_entregue':
      case 'insucesso':
        return StatusEntrega.insucesso;
      default:
        return StatusEntrega.desconhecido;
    }
  }

  String get rotulo {
    switch (this) {
      case StatusEntrega.indoParaLoja:
        return 'Indo para a loja';
      case StatusEntrega.aCaminho:
        return 'A caminho do cliente';
      case StatusEntrega.entregue:
        return 'Entregue';
      case StatusEntrega.insucesso:
        return 'Insucesso na entrega';
      case StatusEntrega.desconhecido:
        return 'Status desconhecido';
    }
  }


  bool get ehAtiva => this == StatusEntrega.indoParaLoja || this == StatusEntrega.aCaminho;
}

class ItemEntrega {
  final String nome;
  final int quantidade;
  final String observacao;
  final List<String> complementos;

  ItemEntrega({
    required this.nome,
    required this.quantidade,
    required this.observacao,
    required this.complementos,
  });

  factory ItemEntrega.fromJson(Map<String, dynamic> json) {
    return ItemEntrega(
      nome: (_pega(json, ['nome', 'produto', 'nome_produto']) ?? '').toString(),
      quantidade: _dbl(json['quantidade'] ?? 1).toInt(),
      observacao: (json['observacao'] ?? '').toString(),
      complementos: (json['complementos'] as List? ?? [])
          .map((c) => c is Map
              ? (c['nome'] ?? c['complemento'] ?? '').toString()
              : c.toString())
          .toList(),
    );
  }
}


class Entrega {
  final String id;
  final String? pedidoId;
  final String lojaNome;
  final String origem;
  final String destino;
  final String pontoReferencia;
  final List<ItemEntrega> itens;
  final double distanciaKm;
  final double valor;
  final StatusEntrega status;
  final String? motivoInsucesso;
  final DateTime? finalizadaEm;

  Entrega({
    required this.id,
    required this.pedidoId,
    required this.lojaNome,
    required this.origem,
    required this.destino,
    required this.pontoReferencia,
    required this.itens,
    required this.distanciaKm,
    required this.valor,
    required this.status,
    required this.motivoInsucesso,
    required this.finalizadaEm,
  });

  factory Entrega.fromJson(Map<String, dynamic> json) {
    return Entrega(
      id: (_pega(json, ['id_pedido', 'id']) ?? '').toString(),
      pedidoId: _pega(json, ['id_pedido', 'pedidoId'])?.toString(),
      lojaNome: (_pega(json, ['nome_loja', 'lojaNome']) ?? '').toString(),
      origem: json['origem']?.toString() ??
          '${json['nome_loja'] ?? ''} · ${json['endereco_loja'] ?? ''}',
      destino: json['destino']?.toString() ?? _destinoDaApi(json),
      pontoReferencia:
          (_pega(json, ['ponto_referencia', 'pontoReferencia']) ?? '').toString(),
      itens: (json['itens'] as List? ?? [])
          .map((i) => ItemEntrega.fromJson(i as Map<String, dynamic>))
          .toList(),
      distanciaKm: _dbl(_pega(json, ['distancia_km', 'distanciaKm'])),
      valor: _dbl(_pega(json, ['valor_entrega', 'valor'])),
      status: StatusEntrega.fromApi(json['status'] as String?),
      motivoInsucesso: (_pega(json, ['motivo', 'motivoInsucesso']))?.toString(),
      finalizadaEm: DateTime.tryParse(
              (_pega(json, ['finalizadaEm', 'data_entrega']) ?? '').toString())
          ?.toLocal(),
    );
  }

  static String _destinoDaApi(Map<String, dynamic> j) {
    final rua = '${j['rua'] ?? ''}, ${j['numero'] ?? ''}'.trim();
    final bairro = '${j['bairro'] ?? ''}'.trim();
    return bairro.isEmpty ? rua : '$rua - $bairro';
  }

  
  String get enderecoDaLoja {
    final prefixo = '$lojaNome · ';
    return origem.startsWith(prefixo) ? origem.substring(prefixo.length) : origem;
  }
}


class MotivoInsucesso {
  final String codigo;
  final String rotulo;

  const MotivoInsucesso(this.codigo, this.rotulo);

  static const lista = [
    MotivoInsucesso('cliente_ausente', 'Cliente ausente'),
    MotivoInsucesso('endereco_nao_encontrado', 'Endereço não encontrado'),
    MotivoInsucesso('cliente_recusou', 'Cliente recusou o pedido'),
    MotivoInsucesso('cliente_nao_atende', 'Cliente não atende o telefone'),
    MotivoInsucesso('outro', 'Outro motivo'),
  ];
}

class GanhoEntrega {
  final String id;
  final String lojaNome;
  final String destino;
  final double valor;
  final DateTime? finalizadaEm;

  GanhoEntrega({
    required this.id,
    required this.lojaNome,
    required this.destino,
    required this.valor,
    required this.finalizadaEm,
  });

  factory GanhoEntrega.fromJson(Map<String, dynamic> json) {
    return GanhoEntrega(
      id: (_pega(json, ['id_pedido', 'id']) ?? '').toString(),
      lojaNome: (_pega(json, ['nome_loja', 'lojaNome']) ?? '').toString(),
      destino: (json['destino'] ?? '').toString(),
      valor: _dbl(_pega(json, ['valor_entrega', 'valor'])),
      finalizadaEm: DateTime.tryParse(
              (_pega(json, ['finalizadaEm', 'data_entrega', 'data']) ?? '')
                  .toString())
          ?.toLocal(),
    );
  }
}


class GanhosDoDia {
  /// AAAA-MM-DD
  final String data;
  final int quantidade;
  final double total;
  final List<GanhoEntrega> entregas;

  GanhosDoDia({
    required this.data,
    required this.quantidade,
    required this.total,
    required this.entregas,
  });

  factory GanhosDoDia.fromJson(Map<String, dynamic> json) {
    return GanhosDoDia(
      data: (json['data'] as String?) ??
          DateTime.now().toIso8601String().substring(0, 10),
      quantidade:
          _dbl(_pega(json, ['quantidade_entregas', 'quantidade'])).toInt(),
      total: _dbl(_pega(json, ['total_ganhos', 'total'])),
      entregas: (json['entregas'] as List? ?? [])
          .map((e) => GanhoEntrega.fromJson(e as Map<String, dynamic>))
          .toList(),
    );
  }


  String get dataFormatada {
    final partes = data.split('-');
    if (partes.length != 3) return data;
    return '${partes[2]}/${partes[1]}/${partes[0]}';
  }
}

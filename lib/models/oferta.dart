double _dbl(dynamic v) =>
    v is num ? v.toDouble() : (double.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0);

dynamic _pega(Map<String, dynamic> j, List<String> chaves) {
  for (final c in chaves) {
    if (j[c] != null) return j[c];
  }
  return null;
}


class OfertaEntrega {
  final String id;
  final String origem;
  final String destino;
  final double distanciaKm;
  final double valor;

 
  final int prazoSegundos;


  final int segundosRestantes;

  OfertaEntrega({
    required this.id,
    required this.origem,
    required this.destino,
    required this.distanciaKm,
    required this.valor,
    required this.prazoSegundos,
    required this.segundosRestantes,
  });

  factory OfertaEntrega.fromJson(Map<String, dynamic> json) {
    return OfertaEntrega(
      id: (_pega(json, ['id_oferta', 'id']) ?? '').toString(),
      origem: (json['origem'] ?? '').toString(),
      destino: (json['destino'] ?? '').toString(),
      distanciaKm: _dbl(_pega(json, ['distancia_km', 'distanciaKm'])),
      valor: _dbl(_pega(json, ['valor_entrega', 'valor'])),
      prazoSegundos: (_pega(json, ['prazoSegundos']) as num?)?.toInt() ?? 0,
      segundosRestantes:
          (_pega(json, ['segundosRestantes']) as num?)?.toInt() ?? 0,
    );
  }

  /// Item de `GET /entregador/ofertas`. O prazo vem como horário
  /// (`prazo_resposta`, `data_criacao`): converte em segundos.
  factory OfertaEntrega.daApi(Map<String, dynamic> json) {
    final base = OfertaEntrega.fromJson(json);
    final criada =
        DateTime.tryParse('${json['data_criacao'] ?? ''}')?.toUtc();
    final prazo =
        DateTime.tryParse('${json['prazo_resposta'] ?? ''}')?.toUtc();
    if (criada == null || prazo == null) return base;
    final total = prazo.difference(criada).inSeconds;
    final restante = prazo.difference(DateTime.now().toUtc()).inSeconds;
    return OfertaEntrega(
      id: base.id,
      origem: base.origem,
      destino: base.destino,
      distanciaKm: base.distanciaKm,
      valor: base.valor,
      prazoSegundos: total < 1 ? 1 : total,
      segundosRestantes: restante < 0 ? 0 : restante,
    );
  }
}


class RespostaOferta {
  final OfertaEntrega? oferta;
  final String? mensagemEncerrada;

  RespostaOferta({required this.oferta, required this.mensagemEncerrada});

  factory RespostaOferta.fromJson(Map<String, dynamic> json) {
    final oferta = json['oferta'];
    final encerrada = json['encerrada'];
    return RespostaOferta(
      oferta: oferta is Map<String, dynamic> ? OfertaEntrega.fromJson(oferta) : null,
      mensagemEncerrada:
          encerrada is Map ? encerrada['mensagem'] as String? : null,
    );
  }
}


class Loja {
  final String id;
  final String nome;
  final String categoria;
  final String? fotoUrl;
  final int tempoEstimadoMin;
  final double taxaEntrega;
  final bool aberta;

   
  final double? mediaAvaliacao;
  final int totalAvaliacoes;

  const Loja({
    required this.id,
    required this.nome,
    required this.categoria,
    required this.fotoUrl,
    required this.tempoEstimadoMin,
    required this.taxaEntrega,
    required this.aberta,
    this.mediaAvaliacao,
    this.totalAvaliacoes = 0,
  });

  factory Loja.fromJson(Map<String, dynamic> json) {
    return Loja(
      id: (json['id_loja'] ?? json['id'] ?? '').toString(),
      nome: json['nome'] as String? ?? 'Sem nome',
      categoria: json['categoria'] as String? ?? 'Outros',
      fotoUrl: (json['foto'] ?? json['fotoUrl']) as String?,
      tempoEstimadoMin:
          _numero(json['tempo_estimado'] ?? json['tempoEstimadoMin'])?.toInt() ??
              0,
      taxaEntrega: _numero(json['taxa'] ?? json['taxaEntrega'])?.toDouble() ?? 0,
    
      aberta: json['aberta'] as bool? ?? false,
      mediaAvaliacao:
          _numero(json['media_avaliacoes'] ?? json['mediaAvaliacao'])
              ?.toDouble(),
      totalAvaliacoes:
          _numero(json['total_avaliacoes'] ?? json['totalAvaliacoes'])
                  ?.toInt() ??
              0,
    );
  }

  /// A API manda números como texto ("25.00"); aceita os dois.
  static num? _numero(dynamic v) {
    if (v == null) return null;
    if (v is num) return v;
    return num.tryParse(v.toString().replaceAll(',', '.'));
  }

  String get mediaFormatada =>
      mediaAvaliacao == null ? '' : mediaAvaliacao!.toStringAsFixed(1).replaceAll('.', ',');

  String get taxaFormatada {
    if (taxaEntrega <= 0) return 'Grátis';
    return 'R\$ ${taxaEntrega.toStringAsFixed(2).replaceAll('.', ',')}';
  }
}

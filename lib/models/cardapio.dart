num _n(dynamic v) =>
    v is num ? v : (num.tryParse('${v ?? ''}'.replaceAll(',', '.')) ?? 0);

class Categoria {
  final String id;
  final String nome;
  final List<Produto> produtos;

  Categoria({
    required this.id,
    required this.nome,
    required this.produtos,
  });

  factory Categoria.fromJson(Map<String, dynamic> json) {
    return Categoria(
      id: json['id'] ?? '',
      nome: json['nome'] ?? '',
      produtos: (json['produtos'] as List? ?? [])
          .map((p) => Produto.fromJson(p))
          .toList(),
    );
  }

  /// A API devolve uma lista plana (uma linha por produto × grupo × opção).
  /// Aqui ela vira categoria → produto → grupo → opção.
  static List<Categoria> agruparLinhasDaApi(List linhas) {
    final categorias = <String, Map<String, dynamic>>{};
    for (final bruto in linhas) {
      final l = bruto as Map<String, dynamic>;
      final idCat = '${l['id_categoria']}';
      final cat = categorias.putIfAbsent(idCat, () => {
            'id': idCat,
            'nome': l['categoria'] ?? '',
            'produtos': <String, Map<String, dynamic>>{},
          });
      final produtos = cat['produtos'] as Map<String, Map<String, dynamic>>;
      final idProd = '${l['id_produto']}';
      final prod = produtos.putIfAbsent(idProd, () => {
            'id': idProd,
            'nome': l['produto'] ?? '',
            'descricao': l['descricao'] ?? '',
            'precoBase': _n(l['preco']),
            'fotoUrl': l['foto'],
            'disponivel': l['disponivel'] ?? true,
            'grupos': <String, Map<String, dynamic>>{},
          });
      if (l['id_grupo'] == null) continue;
      final grupos = prod['grupos'] as Map<String, Map<String, dynamic>>;
      final idGrupo = '${l['id_grupo']}';
      final grupo = grupos.putIfAbsent(idGrupo, () => {
            'id': idGrupo,
            'titulo': l['grupo_complemento'] ?? '',
            'minQtd': _n(l['minimo_escolhas']).toInt(),
            'maxQtd': _n(l['maximo_escolhas']).toInt(),
            'opcoes': <Map<String, dynamic>>[],
          });
      if (l['id_complemento'] != null) {
        (grupo['opcoes'] as List).add({
          'id': '${l['id_complemento']}',
          'nome': l['complemento'] ?? '',
          'preco': _n(l['preco_complemento']),
        });
      }
    }
    return categorias.values.map((c) {
      final produtos = (c['produtos'] as Map<String, Map<String, dynamic>>)
          .values
          .map((p) => {
                ...p,
                'gruposComplemento':
                    (p['grupos'] as Map<String, Map<String, dynamic>>)
                        .values
                        .toList(),
              })
          .toList();
      return Categoria.fromJson({...c, 'produtos': produtos});
    }).toList();
  }
}

class Produto {
  final String id;
  final String nome;
  final String descricao;
  final double precoBase;
  final String? fotoUrl;
  final bool disponivel;
  final List<GrupoComplemento> gruposComplemento;

  Produto({
    required this.id,
    required this.nome,
    required this.descricao,
    required this.precoBase,
    this.fotoUrl,
    required this.disponivel,
    required this.gruposComplemento,
  });

  factory Produto.fromJson(Map<String, dynamic> json) {
    return Produto(
      id: json['id'] ?? '',
      nome: json['nome'] ?? '',
      descricao: json['descricao'] ?? '',
      precoBase: (json['precoBase'] as num? ?? 0.0).toDouble(),
      fotoUrl: json['fotoUrl'],
      disponivel: json['disponivel'] ?? true,
      gruposComplemento: (json['gruposComplemento'] as List? ?? [])
          .map((g) => GrupoComplemento.fromJson(g))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'nome': nome,
        'descricao': descricao,
        'precoBase': precoBase,
        'fotoUrl': fotoUrl,
        'disponivel': disponivel,
        'gruposComplemento': gruposComplemento.map((g) => g.toJson()).toList(),
      };
}

class GrupoComplemento {
  final String id;
  final String titulo;
  final int minQtd;
  final int maxQtd;
  final List<OpcaoComplemento> opcoes;

  GrupoComplemento({
    required this.id,
    required this.titulo,
    required this.minQtd,
    required this.maxQtd,
    required this.opcoes,
  });

  factory GrupoComplemento.fromJson(Map<String, dynamic> json) {
    return GrupoComplemento(
      id: json['id'] ?? '',
      titulo: json['titulo'] ?? '',
      minQtd: json['minQtd'] ?? 0,
      maxQtd: json['maxQtd'] ?? 1,
      opcoes: (json['opcoes'] as List? ?? [])
          .map((o) => OpcaoComplemento.fromJson(o))
          .toList(),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'titulo': titulo,
        'minQtd': minQtd,
        'maxQtd': maxQtd,
        'opcoes': opcoes.map((o) => o.toJson()).toList(),
      };
}

class OpcaoComplemento {
  final String id;
  final String nome;
  final double preco;

  OpcaoComplemento({
    required this.id,
    required this.nome,
    required this.preco,
  });

  factory OpcaoComplemento.fromJson(Map<String, dynamic> json) {
    return OpcaoComplemento(
      id: json['id'] ?? '',
      nome: json['nome'] ?? '',
      preco: (json['preco'] as num? ?? 0.0).toDouble(),
    );
  }

  Map<String, dynamic> toJson() => {'id': id, 'nome': nome, 'preco': preco};
}

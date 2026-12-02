import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

import '../config.dart';
import 'firestore_rest.dart';
import 'modelos.dart';
import 'sessao_google.dart';

/// Reduz a foto para caber num documento do Firestore (limite de 1 MB), do
/// mesmo jeito do CitoAtlas: até 1024 px, JPEG, base64 abaixo de ~250 mil
/// caracteres. Pesado: rode em isolate (`compute`).
Uint8List comprimirParaCatalogo(Uint8List bytes) {
  final lida = img.decodeImage(bytes);
  if (lida == null) {
    throw const FormatException('Não foi possível ler esta imagem.');
  }
  final original = img.bakeOrientation(lida);

  img.Image redimensionar(img.Image origem, int lado) {
    final maior = origem.width > origem.height ? origem.width : origem.height;
    if (maior <= lado) return origem;
    return origem.width >= origem.height
        ? img.copyResize(origem, width: lado, interpolation: img.Interpolation.average)
        : img.copyResize(origem, height: lado, interpolation: img.Interpolation.average);
  }

  const limiteBase64 = 250000;
  var imagem = redimensionar(original, 1024);
  var jpeg = img.encodeJpg(imagem, quality: 78);
  if (base64Encode(jpeg).length > limiteBase64) {
    jpeg = img.encodeJpg(imagem, quality: 65);
  }
  if (base64Encode(jpeg).length > limiteBase64) {
    imagem = redimensionar(original, 800);
    jpeg = img.encodeJpg(imagem, quality: 65);
  }
  return jpeg;
}

/// Estado e operações do módulo de catálogo (CitoAtlas). Junta o acesso ao
/// banco ([CatalogoRemoto]) com o login ([SessaoGoogle]).
class ControleCatalogo extends ChangeNotifier {
  ControleCatalogo({SessaoGoogle? sessao}) : sessao = sessao ?? SessaoGoogle() {
    remoto = CatalogoRemoto(tokenDoUsuario: this.sessao.idToken);
    this.sessao.addListener(_aoMudarSessao);
  }

  final SessaoGoogle sessao;
  late final CatalogoRemoto remoto;

  final List<Lamina> laminas = [];
  Map<String, int>? _votos;
  final Map<String, Avaliacao> _minhas = {};
  final Map<String, PredicaoSalva> _predicoes = {};
  final List<Pasta> _pastas = [];
  final Map<String, String> _vinculos = {}; // lâmina -> pasta (só as minhas)
  String? _erroPastas;
  String? _proximoToken;
  bool _fim = false;
  bool _carregando = false;
  bool _carregandoTodas = false;
  bool _iniciou = false;
  ErroCatalogo? _erro;

  bool get carregando => _carregando;
  bool get carregandoTodas => _carregandoTodas;
  bool get fim => _fim;
  ErroCatalogo? get erro => _erro;

  /// Null enquanto a contagem não chegou (ou se ela falhou).
  bool get votosDisponiveis => _votos != null;

  UsuarioCatalogo? get usuario => sessao.usuario;

  int? votosDe(String slideId) => _votos == null ? null : (_votos![slideId] ?? 0);

  Avaliacao? minhaAvaliacaoDe(String slideId) => _minhas[slideId];

  /// Predição de IA que o próprio usuário gravou para a lâmina, se houver.
  PredicaoSalva? predicaoDe(String slideId) => _predicoes[slideId];

  /// Pastas pessoais do usuário (vazio sem login).
  List<Pasta> get pastas => List.unmodifiable(_pastas);

  /// Motivo, se o banco não deixou ler ou gravar as pastas (ex.: regras ainda não publicadas).
  String? get erroPastas => _erroPastas;

  /// ID da pasta em que a lâmina está, ou null.
  String? pastaIdDe(String slideId) => _vinculos[slideId];

  Pasta? pastaDe(String slideId) {
    final id = _vinculos[slideId];
    if (id == null) return null;
    for (final p in _pastas) {
      if (p.id == id) return p;
    }
    return null;
  }

  int contagemDaPasta(String pastaId) =>
      _vinculos.values.where((v) => v == pastaId).length;

  bool ehCriador(Lamina l) =>
      usuario != null && l.criadorId != null && l.criadorId == usuario!.uid;

  // ---------------------------------------------------------------- leitura

  Future<void> iniciar() async {
    if (_iniciou) return;
    _iniciou = true;
    await Future.wait([carregarMais(), _carregarVotos()]);
  }

  Future<void> recarregar() async {
    laminas.clear();
    _proximoToken = null;
    _fim = false;
    _erro = null;
    _votos = null;
    _iniciou = true;
    notifyListeners();
    await Future.wait([carregarMais(), _carregarVotos(), _carregarMinhas()]);
  }

  Future<void> carregarMais() async {
    if (_carregando || _fim) return;
    _carregando = true;
    _erro = null;
    notifyListeners();
    try {
      final pagina = await remoto.listarLaminas(
        token: _proximoToken,
        tamanho: 24,
      );
      laminas.addAll(pagina.itens);
      _proximoToken = pagina.proximoToken;
      _fim = pagina.proximoToken == null;
    } on ErroCatalogo catch (e) {
      _erro = e;
    } catch (e) {
      _erro = ErroCatalogo(TipoErroCatalogo.inesperado, 'Erro inesperado: $e');
    } finally {
      _carregando = false;
      notifyListeners();
    }
  }

  /// Carrega o catálogo inteiro. Só é chamada por clique do usuário, nunca na abertura.
  Future<void> carregarTodas() async {
    if (_carregandoTodas) return;
    _carregandoTodas = true;
    notifyListeners();
    try {
      while (!_fim && _erro == null) {
        if (_carregando) {
          await Future<void>.delayed(const Duration(milliseconds: 150));
        } else {
          await carregarMais();
        }
      }
    } finally {
      _carregandoTodas = false;
      notifyListeners();
    }
  }

  Future<void> _carregarVotos() async {
    try {
      _votos = await remoto.contarVotos();
    } catch (_) {
      _votos = null; // a contagem é um complemento: sem ela, o catálogo segue
    }
    notifyListeners();
  }

  Future<void> _carregarMinhas() async {
    final u = usuario;
    _minhas.clear();
    _predicoes.clear();
    _pastas.clear();
    _vinculos.clear();
    _erroPastas = null;
    if (u != null) {
      try {
        _pastas.addAll(await remoto.pastasDoUsuario(u.uid));
        _vinculos.addAll(await remoto.vinculosDoUsuario(u.uid));
      } on ErroCatalogo catch (e) {
        _erroPastas = e.tipo == TipoErroCatalogo.permissao
            ? 'O banco recusou as pastas. Publique as regras de '
                'firebase/firestore.rules.sugerido (coleções pastas e pastaItens).'
            : e.mensagem;
      } catch (e) {
        _erroPastas = 'Pastas indisponíveis: $e';
      }
      try {
        for (final a in await remoto.avaliacoesDoUsuario(u.uid)) {
          _minhas[a.slideId] = a;
        }
      } catch (_) {/* sem as avaliações, tudo aparece como pendente */}
      try {
        for (final p in await remoto.predicoesDoUsuario(u.uid)) {
          _predicoes[p.slideId] = p;
        }
      } catch (_) {/* sem as predições, o app segue sem elas */}
    }
    notifyListeners();
  }

  void _aoMudarSessao() {
    _carregarMinhas();
  }

  // ------------------------------------------------------------------ escrita

  Future<Pasta> criarPasta(String nome) async {
    final u = _exigirUsuario();
    final nova = await remoto.criarPasta(u.uid, nome);
    _pastas
      ..add(nova)
      ..sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    notifyListeners();
    return nova;
  }

  Future<void> renomearPasta(Pasta p, String nome) async {
    _exigirUsuario();
    await remoto.renomearPasta(p.id, nome);
    final i = _pastas.indexWhere((x) => x.id == p.id);
    if (i >= 0) _pastas[i] = p.comNome(nome.trim());
    _pastas.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    notifyListeners();
  }

  Future<void> excluirPasta(Pasta p) async {
    final u = _exigirUsuario();
    final ids = [
      for (final e in _vinculos.entries)
        if (e.value == p.id) e.key,
    ];
    await remoto.excluirPasta(u.uid, p.id, ids);
    for (final id in ids) {
      _vinculos.remove(id);
    }
    _pastas.removeWhere((x) => x.id == p.id);
    notifyListeners();
  }

  /// Salva as lâminas na pasta (ou, com [pastaId] null, tira de qualquer pasta).
  Future<void> colocarNaPasta(Iterable<String> slideIds, String? pastaId) async {
    final u = _exigirUsuario();
    final ids = slideIds.toList();
    await remoto.colocarNaPasta(u.uid, ids, pastaId);
    for (final id in ids) {
      if (pastaId == null) {
        _vinculos.remove(id);
      } else {
        _vinculos[id] = pastaId;
      }
    }
    notifyListeners();
  }

  UsuarioCatalogo _exigirUsuario() {
    final u = usuario;
    if (u == null) {
      throw ErroCatalogo(
        TipoErroCatalogo.naoAutenticado,
        'Entre com sua conta Google para fazer isso.',
      );
    }
    return u;
  }

  Future<Avaliacao> _gravarAvaliacao(
    String slideId,
    Classificacao classificacao,
    String descricao,
    String observacoes,
  ) async {
    final u = _exigirUsuario();
    final a = Avaliacao(
      slideId: slideId,
      userId: u.uid,
      userName: u.nome,
      userEmail: u.email,
      classificacao: classificacao,
      descricao: descricao.trim(),
      observacoes: observacoes.trim(),
      criadaEm: DateTime.now().millisecondsSinceEpoch,
    );
    await remoto.salvarAvaliacao(a);
    return a;
  }

  /// Grava no banco a predição de IA do usuário para a lâmina (exige login).
  Future<void> gravarPredicao(
    Lamina l,
    String sigla,
    double confianca, {
    String modelo = 'colo-ia-app',
  }) async {
    final u = _exigirUsuario();
    final p = PredicaoSalva(
      slideId: l.id,
      userId: u.uid,
      sigla: sigla,
      confianca: confianca,
      modelo: modelo,
      quando: DateTime.now().millisecondsSinceEpoch,
    );
    await remoto.salvarPredicao(p);
    _predicoes[l.id] = p;
    notifyListeners();
  }

  /// Registra (ou refaz) a avaliação cega do usuário para a lâmina.
  Future<void> avaliar(
    Lamina l,
    Classificacao classificacao,
    String descricao,
    String observacoes,
  ) async {
    final jaAvaliada = _minhas.containsKey(l.id);
    final a = await _gravarAvaliacao(l.id, classificacao, descricao, observacoes);
    _minhas[l.id] = a;
    if (!jaAvaliada && _votos != null) {
      _votos![l.id] = (_votos![l.id] ?? 0) + 1;
    }
    notifyListeners();
  }

  /// Próximo ID livre no formato L-0001 (lê todos os IDs já usados).
  Future<String> proximoId() async {
    final ids = await remoto.listarIdsExistentes();
    var maior = 0;
    final padrao = RegExp(r'^L-(\d+)$', caseSensitive: false);
    for (final id in ids) {
      final m = padrao.firstMatch(id.trim());
      if (m != null) {
        final n = int.tryParse(m.group(1)!) ?? 0;
        if (n > maior) maior = n;
      }
    }
    return 'L-${(maior + 1).toString().padLeft(4, '0')}';
  }

  static String _dataIso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Cadastra uma lâmina nova; o criador já a avalia, como no CitoAtlas.
  Future<void> criarLamina({
    required Uint8List jpeg,
    required String patientId,
    required Classificacao classificacao,
    required DateTime data,
    required String descricao,
    required String observacoes,
  }) async {
    final u = _exigirUsuario();
    final agora = DateTime.now().millisecondsSinceEpoch;
    final id = await remoto.criarLamina({
      'patientId': patientId.trim(),
      'imageUrl': 'data:image/jpeg;base64,${base64Encode(jpeg)}',
      'classification': classificacao.sigla,
      'date': _dataIso(data),
      'morphologyDescription': descricao.trim(),
      'notes': observacoes.trim(),
      'creatorId': u.uid,
      'creatorName': u.nome,
      'createdAt': agora,
      'updatedAt': agora,
    });
    final a = await _gravarAvaliacao(id, classificacao, descricao, observacoes);
    _minhas[id] = a;
    await recarregar();
  }

  /// Edita os dados de uma lâmina do próprio usuário. [jpeg] só vai se a foto
  /// foi trocada.
  Future<void> atualizarLamina(
    Lamina l, {
    Uint8List? jpeg,
    required String patientId,
    required Classificacao classificacao,
    required DateTime data,
    required String descricao,
    required String observacoes,
  }) async {
    _exigirUsuario();
    await remoto.atualizarLamina(l.id, {
      'patientId': patientId.trim(),
      if (jpeg != null) 'imageUrl': 'data:image/jpeg;base64,${base64Encode(jpeg)}',
      'classification': classificacao.sigla,
      'date': _dataIso(data),
      'morphologyDescription': descricao.trim(),
      'notes': observacoes.trim(),
      'updatedAt': DateTime.now().millisecondsSinceEpoch,
    });
    final a = await _gravarAvaliacao(l.id, classificacao, descricao, observacoes);
    _minhas[l.id] = a;
    await recarregar();
  }

  Future<void> excluirLamina(Lamina l) async {
    _exigirUsuario();
    await remoto.excluirLamina(l.id);
    _minhas.remove(l.id);
    await recarregar();
  }

  /// Quórum atingido para a lâmina, se a contagem estiver disponível.
  bool quorumAtingido(String slideId) =>
      (votosDe(slideId) ?? 0) >= catalogoVotosParaQuorum;

  @override
  void dispose() {
    sessao.removeListener(_aoMudarSessao);
    sessao.dispose();
    remoto.encerrar();
    super.dispose();
  }
}

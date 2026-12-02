import 'package:flutter/material.dart';

import '../catalogo/controle_catalogo.dart';
import '../catalogo/firestore_rest.dart';
import '../catalogo/modelos.dart';
import '../config.dart';
import '../servicos/classificador.dart';
import '../tema.dart';
import 'chips_classificacao.dart';
import 'form_lamina.dart';
import 'tela_lamina.dart';

/// Foto de uma lâmina: embutida (base64) ou link do Firebase Storage.
class FotoLamina extends StatelessWidget {
  const FotoLamina({
    super.key,
    required this.lamina,
    this.fit = BoxFit.cover,
    this.larguraDecodificada,
  });

  final Lamina lamina;
  final BoxFit fit;

  /// Reduz a decodificação nas miniaturas para poupar memória.
  final int? larguraDecodificada;

  @override
  Widget build(BuildContext context) {
    final erro = ColoredBox(
      color: const Color(0xFF0D1A22),
      child: const Center(
        child: Icon(Icons.broken_image_outlined, color: Colors.white54),
      ),
    );
    final bytes = lamina.bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        fit: fit,
        cacheWidth: larguraDecodificada,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => erro,
      );
    }
    final url = lamina.urlHttps;
    if (url != null) {
      return Image.network(
        url,
        fit: fit,
        cacheWidth: larguraDecodificada,
        excludeFromSemantics: true,
        errorBuilder: (_, __, ___) => erro,
      );
    }
    return erro;
  }
}

enum _FiltroMinha { todas, pendentes, avaliadas }

enum _FiltroUpload { qualquer, hoje, ultimos7, ultimos30, periodo }

enum _Ordem { recentes, antigos, id, menosVotos, maisVotos }

const _idSemPasta = '__sem__';

/// Lista suspensa compacta com rótulo, usada na barra de filtros.
class _Seletor<T> extends StatelessWidget {
  const _Seletor({
    required this.rotulo,
    required this.valor,
    required this.itens,
    required this.aoMudar,
  });

  final String rotulo;
  final T valor;
  final Map<T, String> itens;
  final ValueChanged<T> aoMudar;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 172,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: rotulo,
          isDense: true,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          filled: true,
          fillColor: Colors.white,
          contentPadding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<T>(
            value: valor,
            isExpanded: true,
            isDense: true,
            items: [
              for (final e in itens.entries)
                DropdownMenuItem<T>(
                  value: e.key,
                  child: Text(e.value, overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: (v) {
              if (v != null) aoMudar(v);
            },
          ),
        ),
      ),
    );
  }
}

/// Módulo de catálogo de lâminas (CitoAtlas), no modo profissional.
///
/// Protocolo cego: quem ainda não avaliou uma lâmina não vê classificação,
/// descrição nem observação de ninguém; vê só a foto, o ID, a data e quantos
/// votos ela tem. Depois de avaliar, vê a própria avaliação.
class AbaCatalogo extends StatefulWidget {
  const AbaCatalogo({super.key, required this.controle, this.classificador});

  final ControleCatalogo controle;
  final Classificador? classificador;

  @override
  State<AbaCatalogo> createState() => _AbaCatalogoState();
}

class _AbaCatalogoState extends State<AbaCatalogo> {
  final _busca = TextEditingController();
  String _termo = '';
  _FiltroMinha _minha = _FiltroMinha.todas;
  _FiltroUpload _upload = _FiltroUpload.qualquer;
  DateTimeRange? _periodo;
  _Ordem _ordem = _Ordem.recentes;
  String _pasta = ''; // '' = todas; _idSemPasta; ou o ID de uma pasta minha
  bool _selecionando = false;
  final Set<String> _sel = {};

  @override
  void initState() {
    super.initState();
    widget.controle.iniciar();
  }

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  static int _numeroDoId(Lamina l) {
    final m = RegExp(r'^L-(\d+)$', caseSensitive: false).firstMatch(l.patientId.trim());
    return m == null ? 1 << 50 : int.parse(m.group(1)!);
  }

  /// Lâminas que passam pelos filtros, na ordem escolhida.
  List<Lamina> _filtradas() {
    final c = widget.controle;
    final t = _termo.trim().toLowerCase();
    final agora = DateTime.now();
    final hoje0 = DateTime(agora.year, agora.month, agora.day);
    DateTime? de;
    DateTime? ate;
    switch (_upload) {
      case _FiltroUpload.hoje:
        de = hoje0;
      case _FiltroUpload.ultimos7:
        de = hoje0.subtract(const Duration(days: 6));
      case _FiltroUpload.ultimos30:
        de = hoje0.subtract(const Duration(days: 29));
      case _FiltroUpload.periodo:
        final p = _periodo;
        if (p != null) {
          de = DateTime(p.start.year, p.start.month, p.start.day);
          ate = DateTime(p.end.year, p.end.month, p.end.day, 23, 59, 59, 999);
        }
      case _FiltroUpload.qualquer:
        break;
    }
    final lista = [
      for (final l in c.laminas)
        if ((t.isEmpty || l.idPublico.texto.toLowerCase().contains(t)) &&
            (_minha == _FiltroMinha.todas ||
                (_minha == _FiltroMinha.pendentes) ==
                    (c.minhaAvaliacaoDe(l.id) == null)) &&
            (_pasta.isEmpty ||
                (_pasta == _idSemPasta
                    ? c.pastaIdDe(l.id) == null
                    : c.pastaIdDe(l.id) == _pasta)) &&
            (de == null ||
                !DateTime.fromMillisecondsSinceEpoch(l.criadaEm).isBefore(de)) &&
            (ate == null ||
                !DateTime.fromMillisecondsSinceEpoch(l.criadaEm).isAfter(ate)))
          l,
    ];
    int votos(Lamina l) => c.votosDe(l.id) ?? 0;
    switch (_ordem) {
      case _Ordem.recentes:
        lista.sort((a, b) => b.criadaEm.compareTo(a.criadaEm));
      case _Ordem.antigos:
        lista.sort((a, b) => a.criadaEm.compareTo(b.criadaEm));
      case _Ordem.id:
        lista.sort((a, b) {
          final r = _numeroDoId(a).compareTo(_numeroDoId(b));
          return r != 0 ? r : a.criadaEm.compareTo(b.criadaEm);
        });
      case _Ordem.menosVotos:
        lista.sort((a, b) {
          final r = votos(a).compareTo(votos(b));
          return r != 0 ? r : b.criadaEm.compareTo(a.criadaEm);
        });
      case _Ordem.maisVotos:
        lista.sort((a, b) {
          final r = votos(b).compareTo(votos(a));
          return r != 0 ? r : b.criadaEm.compareTo(a.criadaEm);
        });
    }
    return lista;
  }

  void _aviso(String texto) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(texto)));
  }

  Future<void> _escolherUpload(_FiltroUpload v) async {
    if (v != _FiltroUpload.periodo) {
      setState(() => _upload = v);
      return;
    }
    final agora = DateTime.now();
    final p = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: agora,
      initialDateRange: _periodo,
      helpText: 'Período do upload',
      saveText: 'Aplicar',
    );
    if (p != null) {
      setState(() {
        _periodo = p;
        _upload = _FiltroUpload.periodo;
      });
    }
  }

  String _rotuloPeriodo() {
    final p = _periodo;
    if (p == null) return 'Período…';
    return '${formatarData(p.start)} a ${formatarData(p.end)}';
  }

  // ----------------------------------------------------------- pastas pessoais

  Future<bool> _exigirLogin() async {
    if (widget.controle.sessao.logado) return true;
    _aviso('Entre com o Google para usar suas pastas.');
    return false;
  }

  Future<String?> _pedirNome(String titulo, {String inicial = ''}) {
    final campo = TextEditingController(text: inicial);
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(titulo),
        content: TextField(
          controller: campo,
          autofocus: true,
          maxLength: 60,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'ex.: Lote de agosto, Para revisar',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(campo.text.trim()),
            child: const Text('Salvar'),
          ),
        ],
      ),
    );
  }

  Future<Pasta?> _criarPasta() async {
    final nome = await _pedirNome('Nova pasta');
    if (nome == null || nome.isEmpty) return null;
    final c = widget.controle;
    if (c.pastas.any((p) => p.nome.toLowerCase() == nome.toLowerCase())) {
      _aviso('Já existe uma pasta com esse nome.');
      return null;
    }
    try {
      return await c.criarPasta(nome);
    } catch (e) {
      _aviso('Não foi possível criar a pasta: $e');
      return null;
    }
  }

  /// Escolhe uma pasta (ou cria uma) e guarda nela as lâminas selecionadas.
  Future<void> _salvarSelecionadasNaPasta() async {
    if (_sel.isEmpty || !await _exigirLogin()) return;
    final c = widget.controle;
    final escolha = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              leading: const Icon(Icons.create_new_folder_outlined),
              title: const Text('Nova pasta…'),
              onTap: () => Navigator.of(ctx).pop('__nova__'),
            ),
            for (final p in c.pastas)
              ListTile(
                leading: const Icon(Icons.folder_outlined),
                title: Text(p.nome),
                trailing: Text('${c.contagemDaPasta(p.id)}'),
                onTap: () => Navigator.of(ctx).pop(p.id),
              ),
          ],
        ),
      ),
    );
    if (escolha == null || !mounted) return;
    String? pastaId = escolha;
    if (escolha == '__nova__') {
      pastaId = (await _criarPasta())?.id;
      if (pastaId == null || !mounted) return;
    }
    await _moverSelecionadas(pastaId);
  }

  Future<void> _moverSelecionadas(String? pastaId) async {
    if (_sel.isEmpty || !await _exigirLogin()) return;
    final c = widget.controle;
    final n = _sel.length;
    try {
      await c.colocarNaPasta(_sel.toList(), pastaId);
      if (!mounted) return;
      final nome = pastaId == null ? null : c.pastaDe(_sel.first)?.nome;
      setState(() {
        _sel.clear();
        _selecionando = false;
      });
      _aviso(pastaId == null
          ? '$n lâmina(s) fora das pastas.'
          : '$n lâmina(s) salva(s)${nome == null ? '' : ' em “$nome”'}.');
    } catch (e) {
      _aviso('Não foi possível salvar nas pastas: $e');
    }
  }

  Future<void> _selecionarTodasFiltradas() async {
    final c = widget.controle;
    if (!c.fim) await c.carregarTodas(); // só carrega tudo porque o usuário pediu
    if (!mounted) return;
    setState(() => _sel.addAll(_filtradas().map((l) => l.id)));
  }

  Future<void> _gerenciarPastas() async {
    if (!await _exigirLogin() || !mounted) return;
    final c = widget.controle;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: c,
        builder: (ctx, _) => SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.of(ctx).size.height * 0.75,
            ),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                const Text(
                  'Minhas pastas',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                const Text(
                  'As pastas ficam salvas no banco de dados e só você as vê. '
                  'Excluir uma pasta não exclui as lâminas.',
                  style: TextStyle(fontSize: 13, color: Cores.tintaFraca),
                ),
                if (c.erroPastas != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      c.erroPastas!,
                      style: const TextStyle(color: Color(0xFF9B2C2C)),
                    ),
                  ),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _criarPasta,
                  icon: const Icon(Icons.create_new_folder_outlined),
                  label: const Text('Nova pasta'),
                ),
                if (c.pastas.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Text('Você ainda não criou nenhuma pasta.'),
                  ),
                for (final p in c.pastas)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.folder_outlined),
                    title: Text(p.nome),
                    subtitle: Text('${c.contagemDaPasta(p.id)} lâmina(s)'),
                    onTap: () {
                      setState(() => _pasta = p.id);
                      Navigator.of(ctx).pop();
                    },
                    trailing: PopupMenuButton<String>(
                      onSelected: (acao) async {
                        if (acao == 'renomear') {
                          final nome = await _pedirNome('Renomear pasta', inicial: p.nome);
                          if (nome == null || nome.isEmpty) return;
                          try {
                            await c.renomearPasta(p, nome);
                          } catch (e) {
                            _aviso('Não foi possível renomear: $e');
                          }
                        } else if (acao == 'excluir') {
                          if (!ctx.mounted) return;
                          final ok = await showDialog<bool>(
                            context: ctx,
                            builder: (d) => AlertDialog(
                              title: Text('Excluir “${p.nome}”?'),
                              content: const Text('As lâminas continuam no catálogo.'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.of(d).pop(false),
                                  child: const Text('Cancelar'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.of(d).pop(true),
                                  child: const Text('Excluir'),
                                ),
                              ],
                            ),
                          );
                          if (ok != true) return;
                          try {
                            await c.excluirPasta(p);
                            if (_pasta == p.id && mounted) setState(() => _pasta = '');
                          } catch (e) {
                            _aviso('Não foi possível excluir: $e');
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'renomear', child: Text('Renomear')),
                        PopupMenuItem(value: 'excluir', child: Text('Excluir')),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Barra com os filtros (avaliação, pasta, data do upload) e a ordenação.
  Widget _barraFiltros(ControleCatalogo c) {
    final pastas = <String, String>{
      '': 'Todas as lâminas',
      _idSemPasta: 'Fora das minhas pastas',
      for (final p in c.pastas) p.id: '${p.nome} (${c.contagemDaPasta(p.id)})',
    };
    final pastaAtual = pastas.containsKey(_pasta) ? _pasta : '';
    return Wrap(
      spacing: 8,
      runSpacing: 10,
      children: [
        _Seletor<_FiltroMinha>(
          rotulo: 'Minha avaliação',
          valor: _minha,
          itens: const {
            _FiltroMinha.todas: 'Todas',
            _FiltroMinha.pendentes: 'Pendentes',
            _FiltroMinha.avaliadas: 'Já avaliadas',
          },
          aoMudar: (v) => setState(() => _minha = v),
        ),
        _Seletor<String>(
          rotulo: 'Pasta',
          valor: pastaAtual,
          itens: pastas,
          aoMudar: (v) => setState(() => _pasta = v),
        ),
        _Seletor<_FiltroUpload>(
          rotulo: 'Data do upload',
          valor: _upload,
          itens: {
            _FiltroUpload.qualquer: 'Qualquer data',
            _FiltroUpload.hoje: 'Hoje',
            _FiltroUpload.ultimos7: 'Últimos 7 dias',
            _FiltroUpload.ultimos30: 'Últimos 30 dias',
            _FiltroUpload.periodo: _rotuloPeriodo(),
          },
          aoMudar: _escolherUpload,
        ),
        _Seletor<_Ordem>(
          rotulo: 'Ordenar por',
          valor: _ordem,
          itens: const {
            _Ordem.recentes: 'Upload mais recente',
            _Ordem.antigos: 'Upload mais antigo',
            _Ordem.id: 'ID (L-0001…)',
            _Ordem.menosVotos: 'Menos avaliações',
            _Ordem.maisVotos: 'Mais avaliações',
          },
          aoMudar: (v) => setState(() => _ordem = v),
        ),
      ],
    );
  }

  /// Barra de seleção: guardar em pasta, tirar da pasta, selecionar tudo.
  Widget _barraSelecao() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Cores.tealClaro,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _sel.isEmpty
                ? 'Toque nas lâminas para selecionar.'
                : '${_sel.length} lâmina(s) selecionada(s)',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton(
                onPressed: () => setState(
                  () => _sel.addAll(_filtradas().map((l) => l.id)),
                ),
                child: const Text('Todas as visíveis'),
              ),
              OutlinedButton(
                onPressed: _selecionarTodasFiltradas,
                child: const Text('Todas as filtradas'),
              ),
              OutlinedButton(
                onPressed: _sel.isEmpty ? null : () => setState(_sel.clear),
                child: const Text('Limpar'),
              ),
              FilledButton.icon(
                onPressed: _sel.isEmpty ? null : _salvarSelecionadasNaPasta,
                icon: const Icon(Icons.folder_outlined),
                label: const Text('Salvar na pasta'),
              ),
              OutlinedButton(
                onPressed: _sel.isEmpty ? null : () => _moverSelecionadas(null),
                child: const Text('Tirar da pasta'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _entrar() async {
    final sessao = widget.controle.sessao;
    await sessao.entrar();
    if (!mounted) return;
    final erro = sessao.erro;
    if (erro != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(erro), duration: const Duration(seconds: 8)),
      );
    }
  }

  Future<void> _novaLamina({bool camera = false}) async {
    final c = widget.controle;
    if (!c.sessao.logado) {
      final entrar = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Entre com o Google'),
          content: const Text(
            'Para cadastrar lâminas, é preciso estar autenticado com uma conta '
            'Google. Isso garante a autoria científica e a rastreabilidade dos '
            'registros.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Agora não'),
            ),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Entrar'),
            ),
          ],
        ),
      );
      if (entrar != true) return;
      await _entrar();
      if (!c.sessao.logado || !mounted) return;
    }
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => FormLamina(controle: c, abrirCameraAoIniciar: camera),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controle;
    return ListenableBuilder(
      listenable: c,
      builder: (context, _) {
        final lista = _filtradas();
        return Scaffold(
          backgroundColor: Colors.transparent,
          floatingActionButton: _selecionando
              ? null
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    FloatingActionButton.small(
                      heroTag: 'foto-rapida',
                      tooltip: 'Foto rápida pela câmera',
                      onPressed: () => _novaLamina(camera: true),
                      child: const Icon(Icons.photo_camera_outlined),
                    ),
                    const SizedBox(height: 10),
                    FloatingActionButton.extended(
                      heroTag: 'nova-lamina',
                      onPressed: _novaLamina,
                      icon: const Icon(Icons.add_a_photo_outlined),
                      label: const Text('Nova lâmina'),
                    ),
                  ],
                ),
          body: RefreshIndicator(
            onRefresh: c.recarregar,
            child: CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                  sliver: SliverList(
                    delegate: SliverChildListDelegate([
                      const _AvisoCego(),
                      const SizedBox(height: 12),
                      _LinhaLogin(controle: c, aoEntrar: _entrar),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _busca,
                        onChanged: (v) => setState(() => _termo = v),
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          hintText: 'Buscar pelo ID (ex.: L-0012)',
                          prefixIcon: const Icon(Icons.search),
                          suffixIcon: _termo.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Limpar busca',
                                  icon: const Icon(Icons.close),
                                  onPressed: () {
                                    _busca.clear();
                                    setState(() => _termo = '');
                                  },
                                ),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          filled: true,
                          fillColor: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 10),
                      _barraFiltros(c),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          TextButton.icon(
                            onPressed: () => setState(() {
                              _selecionando = !_selecionando;
                              if (!_selecionando) _sel.clear();
                            }),
                            icon: Icon(_selecionando
                                ? Icons.close
                                : Icons.checklist_rtl_outlined),
                            label: Text(_selecionando ? 'Cancelar seleção' : 'Selecionar'),
                          ),
                          TextButton.icon(
                            onPressed: _gerenciarPastas,
                            icon: const Icon(Icons.folder_outlined),
                            label: const Text('Minhas pastas'),
                          ),
                        ],
                      ),
                      if (_selecionando) ...[
                        _barraSelecao(),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        '${lista.length} de ${c.laminas.length} lâminas carregadas',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Cores.tintaFraca,
                        ),
                      ),
                      const SizedBox(height: 12),
                    ]),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  sliver: SliverGrid(
                    gridDelegate:
                        const SliverGridDelegateWithMaxCrossAxisExtent(
                      maxCrossAxisExtent: 230,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: 0.82,
                    ),
                    delegate: SliverChildBuilderDelegate(
                      (context, i) => _CartaoLamina(
                        lamina: lista[i],
                        controle: c,
                        selecionando: _selecionando,
                        selecionada: _sel.contains(lista[i].id),
                        aoAbrir: () {
                          if (_selecionando) {
                            setState(() {
                              final id = lista[i].id;
                              if (!_sel.remove(id)) _sel.add(id);
                            });
                            return;
                          }
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => TelaLamina(
                                controle: c,
                                lamina: lista[i],
                                classificador: widget.classificador,
                                fila: lista,
                              ),
                            ),
                          );
                        },
                      ),
                      childCount: lista.length,
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                    child: _Rodape(controle: c, vazia: lista.isEmpty),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _AvisoCego extends StatelessWidget {
  const _AvisoCego();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Cores.tealClaro,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.visibility_off_outlined, color: Cores.teal, size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'Avaliação cega. Ao avaliar uma lâmina, seu resultado fica sob '
              'sigilo e não altera a visão dos demais analistas. O quórum '
              'oficial exige a concordância de pelo menos '
              '$catalogoVotosParaQuorum citopatologistas.',
              style: TextStyle(fontSize: 14, height: 1.45, color: Cores.tinta),
            ),
          ),
        ],
      ),
    );
  }
}

class _LinhaLogin extends StatelessWidget {
  const _LinhaLogin({required this.controle, required this.aoEntrar});

  final ControleCatalogo controle;
  final VoidCallback aoEntrar;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controle.sessao,
      builder: (context, _) {
        final s = controle.sessao;
        if (s.entrando) {
          return const Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              SizedBox(width: 12),
              Text('Entrando…'),
            ],
          );
        }
        final u = s.usuario;
        if (u == null) {
          return Row(
            children: [
              const Expanded(
                child: Text(
                  'Para avaliar e cadastrar lâminas, entre com o Google.',
                  style: TextStyle(fontSize: 14, color: Cores.tintaFraca),
                ),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                onPressed: aoEntrar,
                icon: const Icon(Icons.login),
                label: const Text('Entrar'),
              ),
            ],
          );
        }
        return Row(
          children: [
            const Icon(Icons.verified_user_outlined, color: Cores.teal),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                u.nome,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            TextButton(onPressed: s.sair, child: const Text('Sair')),
          ],
        );
      },
    );
  }
}

class _CartaoLamina extends StatelessWidget {
  const _CartaoLamina({
    required this.lamina,
    required this.controle,
    required this.aoAbrir,
    this.selecionando = false,
    this.selecionada = false,
  });

  final Lamina lamina;
  final ControleCatalogo controle;
  final VoidCallback aoAbrir;
  final bool selecionando;
  final bool selecionada;

  @override
  Widget build(BuildContext context) {
    final id = lamina.idPublico;
    final minha = controle.minhaAvaliacaoDe(lamina.id);
    final votos = controle.votosDe(lamina.id);
    final quorum = votos != null && votos >= catalogoVotosParaQuorum;
    final textoVotos = votos == null
        ? 'votos indisponíveis'
        : votos == 0
            ? 'Sem votos ainda'
            : quorum
                ? '$votos votos · quórum atingido'
                : '$votos/$catalogoVotosParaQuorum avaliações';
    final chips = chipsDaLamina(minha, controle.predicaoDe(lamina.id));
    final rotuloSelo = minha != null
        ? 'sua avaliação: ${minha.classificacao.sigla}'
        : 'pendente de sua avaliação';

    return Semantics(
      button: true,
      label: '${id.texto}, ${formatarData(lamina.quando)}, $textoVotos, $rotuloSelo',
      excludeSemantics: true,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: aoAbrir,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    FotoLamina(lamina: lamina, larguraDecodificada: 480),
                    if (selecionando)
                      Positioned(
                        top: 4,
                        left: 4,
                        child: Icon(
                          selecionada
                              ? Icons.check_circle
                              : Icons.radio_button_unchecked,
                          color: selecionada ? Cores.teal : Colors.white,
                          size: 28,
                          shadows: const [Shadow(blurRadius: 4, color: Colors.black54)],
                        ),
                      ),
                    Positioned(
                      top: 8,
                      right: 8,
                      child: _Selo(
                        texto: minha != null
                            ? minha.classificacao.sigla
                            : 'Pendente',
                        icone: minha != null
                            ? Icons.check_circle_outline
                            : Icons.lock_outline,
                        cor: minha?.classificacao.cor,
                      ),
                    ),
                    if (chips.isNotEmpty)
                      Positioned(
                        left: 8,
                        right: 8,
                        bottom: 8,
                        child: ChipsClassificacao(itens: chips),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            id.texto,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                        ),
                        Text(
                          formatarData(lamina.quando),
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: Cores.tintaFraca,
                          ),
                        ),
                      ],
                    ),
                    if (controle.pastaDe(lamina.id) != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '📁 ${controle.pastaDe(lamina.id)!.nome}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Cores.teal,
                        ),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Text(
                      textoVotos,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: quorum ? const Color(0xFF2E7D62) : Cores.tintaFraca,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo({required this.texto, required this.icone, this.cor});

  final String texto;
  final IconData icone;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: (cor ?? const Color(0xFF0D1A22)).withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icone, size: 13, color: Colors.white),
          const SizedBox(width: 4),
          Text(
            texto,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _Rodape extends StatelessWidget {
  const _Rodape({required this.controle, required this.vazia});

  final ControleCatalogo controle;
  final bool vazia;

  @override
  Widget build(BuildContext context) {
    final c = controle;
    if (c.carregando) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(12),
          child: CircularProgressIndicator(),
        ),
      );
    }
    final erro = c.erro;
    if (erro != null) {
      return _CartaoErro(erro: erro, aoTentar: c.carregarMais);
    }
    return Column(
      children: [
        if (vazia)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Text(
              'Nenhuma lâmina encontrada.',
              style: TextStyle(color: Cores.tintaFraca),
            ),
          ),
        if (!c.fim)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: c.carregarMais,
            icon: const Icon(Icons.expand_more),
            label: const Text('Carregar mais lâminas'),
          ),
        if (!c.fim) ...[
          const SizedBox(height: 8),
          // Só carrega o catálogo inteiro quando o usuário pede.
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: c.carregandoTodas ? null : c.carregarTodas,
            icon: const Icon(Icons.download_for_offline_outlined),
            label: Text(c.carregandoTodas
                ? 'Carregando todas as lâminas…'
                : 'Carregar todas as lâminas'),
          ),
        ],
        if (!c.votosDisponiveis && c.laminas.isNotEmpty)
          const Padding(
            padding: EdgeInsets.only(top: 12),
            child: Text(
              'A contagem de votos não está disponível agora.',
              style: TextStyle(fontSize: 13, color: Cores.tintaFraca),
            ),
          ),
      ],
    );
  }
}

class _CartaoErro extends StatelessWidget {
  const _CartaoErro({required this.erro, required this.aoTentar});

  final ErroCatalogo erro;
  final VoidCallback aoTentar;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFDECEC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF0B8B8)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Não foi possível carregar o catálogo.',
            style: TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF6B1F1F)),
          ),
          const SizedBox(height: 6),
          Text(
            erro.mensagem,
            style: const TextStyle(color: Color(0xFF6B1F1F), height: 1.4),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: aoTentar,
            icon: const Icon(Icons.refresh),
            label: const Text('Tentar de novo'),
          ),
        ],
      ),
    );
  }
}

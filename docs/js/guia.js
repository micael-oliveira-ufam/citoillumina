// Guia de primeira visita: um convite de boas-vindas com a escolha de perfil e,
// em seguida, um tour curto que destaca um elemento por vez.
//
// O convite aparece sozinho só na primeira visita (marca em localStorage); o
// botão "Como usar" da barra do topo reabre quando a pessoa quiser. Funciona nas
// duas páginas: no índice o tour pode trocar de seção, no catálogo só destaca.

import { el } from './comum.js';

const CHAVE = 'citoillumina.guia.v1';

/** Já viu o guia alguma vez? localStorage pode estar bloqueado (modo privado). */
function jaVisitou() {
  try {
    return localStorage.getItem(CHAVE) != null;
  } catch (_) {
    return true; // sem onde guardar, não insiste a cada carregamento
  }
}

function marcarVisitado(perfil) {
  try {
    localStorage.setItem(CHAVE, JSON.stringify({ perfil, em: new Date().toISOString() }));
  } catch (_) { /* sem localStorage: segue sem marcar */ }
}

// ---------------------------------------------------------------- perfis

/** Os três públicos do site, na ordem em que aparecem no convite. */
export const PERFIS = [
  {
    id: 'paciente',
    icone: '♥',
    titulo: 'Sou paciente ou quero me informar',
    descricao: 'Entender o exame preventivo, a vacina do HPV e o que fazer com um resultado alterado.',
  },
  {
    id: 'profissional',
    icone: '⚗',
    titulo: 'Sou profissional de saúde',
    descricao: 'Analisar um campo de citologia com apoio de IA, consultar o Sistema Bethesda e o catálogo de lâminas.',
  },
  {
    id: 'pesquisa',
    icone: '✦',
    titulo: 'Sou estudante ou pesquisador(a)',
    descricao: 'Ver como o modelo foi treinado, os números da validação e os conjuntos de dados usados.',
  },
];

/**
 * Para onde levar quem escolheu cada perfil, e o que destacar no tour.
 *
 * Devolve `{ secao, passos }`:
 *  - `secao`: id da seção a abrir antes do tour (ex.: 'inicio', 'analise',
 *    'validacao'), ou `null` para ficar onde está;
 *  - `passos`: lista de `{ alvo, titulo, texto }`, onde `alvo` é um seletor CSS
 *    do elemento a destacar. Um passo cujo alvo não existe na página é pulado,
 *    então vale usar seletores que só existem no índice.
 *
 * Seletores úteis já presentes nas páginas:
 *   '.abas'                      a navegação por seções
 *   '#guia-abrir'                o botão "Como usar"
 *   '.faixa-etica'               o aviso de uso acadêmico
 *   '#zona'                      a área de carregar imagem (seção Análise)
 *   '#robustez'                  a opção de verificar robustez
 *   '#modelo-estado'             o estado do download do modelo
 *   '.trilhas'                   os três cartões "por onde começar" (Início)
 *   '.mitos'                     o bloco de mitos e verdades (Início)
 *   '.abas a[data-secao="catalogo"]'   a aba do catálogo
 *   '.abas a[data-secao="validacao"]'  a aba de validação
 */
export function roteiroDoPerfil(perfil) {
  const fim = {
    alvo: '#guia-abrir',
    titulo: 'Reveja quando quiser',
    texto: 'Este botão abre o guia de novo, inclusive para escolher outro perfil.',
  };
  const etica = {
    alvo: '.faixa-etica',
    titulo: 'Ferramenta acadêmica',
    texto: 'Nada aqui substitui o laudo do citopatologista. Toque em "Saiba mais" para entender por quê.',
  };

  if (perfil === 'paciente') {
    return {
      secao: 'inicio',
      passos: [
        { alvo: '.abas', titulo: 'Navegue pelas seções', texto: 'Cada aba leva a um assunto. Para se informar, Início e Bethesda são as mais úteis.' },
        { alvo: '.trilhas', titulo: 'Por onde começar', texto: 'Três caminhos curtos, conforme o que você procura.' },
        { alvo: '.mitos', titulo: 'Mitos e verdades', texto: 'Toque em cada frase para ver se é verdade, com a explicação.' },
        etica,
        fim,
      ],
    };
  }
  if (perfil === 'profissional') {
    return {
      secao: 'analise',
      passos: [
        { alvo: '#zona', titulo: '1. Envie um campo', texto: 'Arraste ou escolha a foto de um campo de citologia em meio líquido. A imagem não sai do seu navegador.' },
        { alvo: '#modelo-estado', titulo: '2. O modelo', texto: 'Na primeira análise o modelo é baixado uma vez; depois fica guardado neste aparelho.' },
        { alvo: 'label:has(#robustez), #robustez', titulo: '3. Verificação de robustez', texto: 'Repete a análise com pequenas variações da imagem e avisa quando o resultado é instável.' },
        { alvo: '.abas a[data-secao="bethesda"]', titulo: 'Sistema Bethesda', texto: 'Referência rápida das categorias e do que o modelo não classifica.' },
        { alvo: '.abas a[data-secao="catalogo"]', titulo: 'Catálogo de lâminas', texto: 'Avalie lâminas do laboratório às cegas e compare a sua leitura com a IA.' },
        etica,
        fim,
      ],
    };
  }
  if (perfil === 'pesquisa') {
    return {
      secao: 'validacao',
      passos: [
        { alvo: '.abas a[data-secao="validacao"]', titulo: 'Validação do algoritmo', texto: 'Métricas no conjunto de teste, matriz de confusão e limitações conhecidas.' },
        { alvo: '.abas a[data-secao="dados"]', titulo: 'Dados e créditos', texto: 'Os conjuntos públicos usados no treino, bibliotecas e como citar.' },
        { alvo: '.abas a[data-secao="exemplos"]', titulo: 'Exemplos', texto: 'Imagens de teste prontas para experimentar a análise.' },
        { alvo: '.abas a[data-secao="analise"]', titulo: 'Análise', texto: 'Rode o modelo (ConvNeXt Large) no navegador e veja o mapa de atenção Grad-CAM.' },
        fim,
      ],
    };
  }
  return { secao: null, passos: [] };
}

/** Tour do catálogo: igual para todos os perfis. */
export const ROTEIRO_CATALOGO = [
  { alvo: '#nova', titulo: 'Cadastre uma lâmina', texto: 'Envie a foto de um campo, dê um ID (L-0001) e a sua classificação. No celular, "Foto pela câmera" abre a câmera direto.' },
  { alvo: '#nota-cega', titulo: 'Avaliação cega', texto: 'Você não vê a classificação dos outros antes de dar a sua. Isso evita influência entre avaliadores.' },
  { alvo: '#segmento-minha', titulo: 'Comece pelo que falta', texto: '"Para avaliar" mostra só as lâminas que você ainda não classificou.' },
  { alvo: '.busca', titulo: 'Busque pelo ID', texto: 'Digite parte do código, como L-0012, para achar uma lâmina.' },
  { alvo: '#filtros-abrir', titulo: 'Filtros e exibição', texto: 'Data, pasta e ordem. Também é aqui que você liga a exibição das classificações e da IA (desligada por padrão).' },
  { alvo: '#grade .lamina-wrap', titulo: 'Abra uma lâmina', texto: 'Toque na foto para ampliar, dar zoom e registrar a sua classificação. Marque "Selecionar" para agir em várias de uma vez.' },
  { alvo: '#menu-mais-btn', titulo: 'Mais ferramentas', texto: 'Comparar IA × humano, baixar imagens por classe e organizar as suas pastas.' },
  { alvo: '#guia-abrir', titulo: 'Reveja quando quiser', texto: 'Este botão abre o tour de novo.' },
];

/** O alvo existe e está na tela (não está dentro de algo oculto)? */
function visivel(seletor) {
  const alvo = document.querySelector(seletor);
  return !!alvo && alvo.getClientRects().length > 0;
}

// ---------------------------------------------------------------- tour

class Tour {
  constructor(passos, { aoTerminar } = {}) {
    this.passos = passos;
    this.i = 0;
    this.aoTerminar = aoTerminar;
    this.veu = null;
    this.foco = null;
    this.balao = null;
    this._aoTeclar = (ev) => {
      if (ev.key === 'Escape') this.fechar();
      else if (ev.key === 'ArrowRight') this.avancar();
      else if (ev.key === 'ArrowLeft') this.voltar();
    };
    this._reposicionar = () => this.posicionar();
  }

  abrir() {
    if (!this.passos.length) return;
    this.veu = el('div', { class: 'tour-veu tour-veu--recorte', onclick: () => this.fechar() });
    this.foco = el('div', { class: 'tour-foco' });
    this.balao = el('div', {
      class: 'tour-balao', role: 'dialog', 'aria-modal': 'true', 'aria-labelledby': 'tour-titulo',
    });
    document.body.append(this.veu, this.foco, this.balao);
    document.addEventListener('keydown', this._aoTeclar);
    window.addEventListener('resize', this._reposicionar);
    window.addEventListener('scroll', this._reposicionar, true);
    this.irPara(0); // rola até o primeiro alvo, se ele estiver fora de vista
  }

  get passo() {
    return this.passos[this.i];
  }

  desenhar() {
    const p = this.passo;
    if (!p) return this.fechar();
    const ultimo = this.i === this.passos.length - 1;

    this.balao.replaceChildren(
      el('h3', { id: 'tour-titulo' }, p.titulo),
      el('p', {}, p.texto),
      el('div', { class: 'tour-balao__rodape' },
        el('span', { class: 'tour-balao__passo' }, `${this.i + 1} de ${this.passos.length}`),
        this.i > 0 && el('button', { class: 'btn btn--sec', type: 'button', onclick: () => this.voltar() }, 'Voltar'),
        el('button', { class: 'btn', type: 'button', onclick: () => this.avancar() }, ultimo ? 'Concluir' : 'Próximo'),
      ),
    );
    // Mede depois de pintar: antes disso offsetHeight ainda é a do passo anterior.
    this.posicionar();
    requestAnimationFrame(() => this.posicionar());
    this.balao.querySelector('.btn:last-child')?.focus();
  }

  posicionar() {
    const p = this.passo;
    if (!p) return;
    const alvo = p.alvo ? document.querySelector(p.alvo) : null;
    const margem = 8;

    if (!alvo) {
      // Sem alvo: balão centralizado e nenhum recorte.
      this.foco.style.cssText = 'display:none';
      this.balao.style.top = `${Math.max(16, window.innerHeight / 2 - this.balao.offsetHeight / 2)}px`;
      this.balao.style.left = `${Math.max(16, window.innerWidth / 2 - this.balao.offsetWidth / 2)}px`;
      return;
    }

    const r = alvo.getBoundingClientRect();
    this.foco.style.cssText = '';
    Object.assign(this.foco.style, {
      top: `${r.top - margem}px`,
      left: `${r.left - margem}px`,
      width: `${r.width + margem * 2}px`,
      height: `${r.height + margem * 2}px`,
    });

    // Balão abaixo do alvo; acima quando não couber; preso à borda se não couber
    // de nenhum dos lados (alvo mais alto que a janela).
    const alturaBalao = this.balao.offsetHeight || 180;
    const larguraBalao = this.balao.offsetWidth || 380;
    const vao = margem + 14;
    const abaixo = r.bottom + vao;
    const acima = r.top - vao - alturaBalao;
    let topo;
    if (abaixo + alturaBalao <= window.innerHeight - 16) topo = abaixo;
    else if (acima >= 16) topo = acima;
    else topo = Math.max(16, window.innerHeight - alturaBalao - 16);
    const esquerda = Math.min(
      Math.max(16, r.left),
      Math.max(16, window.innerWidth - larguraBalao - 16),
    );
    this.balao.style.top = `${topo}px`;
    this.balao.style.left = `${esquerda}px`;
  }

  irPara(i) {
    this.i = i;
    const p = this.passo;
    const alvo = p?.alvo ? document.querySelector(p.alvo) : null;
    if (alvo && this.precisaRolar(alvo)) {
      alvo.scrollIntoView({ block: 'center', behavior: 'smooth' });
      setTimeout(() => this.desenhar(), 340);
      return;
    }
    this.desenhar();
  }

  /**
   * Só rola quando o alvo está mesmo fora de vista. Um alvo na barra fixa está
   * sempre visível: rolar atrás dele não o move e ainda embaralha a página.
   */
  precisaRolar(alvo) {
    if (alvo.closest('.topo')) return false;
    const r = alvo.getBoundingClientRect();
    const topoLivre = document.querySelector('.topo')?.offsetHeight ?? 0;
    return r.top < topoLivre + 8 || r.top > window.innerHeight - 80;
  }

  avancar() {
    if (this.i >= this.passos.length - 1) this.fechar();
    else this.irPara(this.i + 1);
  }

  voltar() {
    if (this.i > 0) this.irPara(this.i - 1);
  }

  fechar() {
    document.removeEventListener('keydown', this._aoTeclar);
    window.removeEventListener('resize', this._reposicionar);
    window.removeEventListener('scroll', this._reposicionar, true);
    for (const n of [this.veu, this.foco, this.balao]) n?.remove();
    this.aoTerminar?.();
  }
}

// ---------------------------------------------------------------- convite

function montarConvite({ aoEscolher, aoDispensar }) {
  const dialogo = el('dialog', { class: 'guia', 'aria-labelledby': 'guia-titulo' });

  const perfis = el('div', { class: 'guia__perfis' },
    PERFIS.map((p) => el('button', {
      class: 'perfil-btn', type: 'button', onclick: () => aoEscolher(p.id),
    },
      el('span', { class: 'perfil-btn__icone', 'aria-hidden': 'true' }, p.icone),
      el('span', {}, el('strong', {}, p.titulo), el('span', {}, p.descricao)),
      el('span', { class: 'perfil-btn__seta', 'aria-hidden': 'true' }, '›'),
    )),
  );

  dialogo.append(
    el('div', { class: 'guia__topo' },
      el('img', { src: 'img/citoilumina.svg', alt: '', width: 54, height: 54 }),
      el('h2', { id: 'guia-titulo' }, 'Boas-vindas ao CitoIllumina'),
      el('p', {}, 'Plataforma de pesquisa da UFAM e da SEMSA Manaus sobre o rastreio do '
        + 'câncer do colo do útero. Leva menos de um minuto para saber por onde começar.'),
    ),
    el('div', { class: 'guia__corpo' },
      el('p', { class: 'guia__pergunta' }, 'O que traz você aqui?'),
      perfis,
      el('div', { class: 'guia__rodape' },
        el('p', { class: 'pequeno' }, 'Você pode rever este guia a qualquer momento pelo botão "Como usar".'),
        el('button', { class: 'btn btn--sec btn--mini', type: 'button', onclick: () => aoDispensar() },
          'Explorar por conta própria'),
      ),
    ),
  );

  document.body.append(dialogo);
  return dialogo;
}

// ---------------------------------------------------------------- entrada

const CHAVE_CATALOGO = 'citoillumina.guia.catalogo.v1';

/**
 * @param {object} opcoes
 * @param {(id: string) => void} [opcoes.irPara] troca a seção (só no índice)
 * @param {'indice'|'catalogo'} [opcoes.pagina] no catálogo, o tour abre direto
 */
export function iniciarGuia({ irPara, pagina = 'indice' } = {}) {
  let dialogo = null;
  let tour = null;

  const fecharDialogo = () => {
    if (dialogo?.open) dialogo.close();
  };

  /** Abre o tour só com os passos cujo alvo está visível agora. */
  const rodarTour = (passos) => {
    tour?.fechar();
    const lista = passos.filter((p) => !p.alvo || visivel(p.alvo));
    if (!lista.length) return;
    tour = new Tour(lista, { aoTerminar: () => { tour = null; } });
    tour.abrir();
  };

  const comecar = (perfil) => {
    marcarVisitado(perfil);
    fecharDialogo();
    const { secao, passos } = roteiroDoPerfil(perfil) || {};
    if (secao && irPara) irPara(secao);
    // A troca de seção acontece no evento hashchange: espera ela pintar antes
    // de decidir quais alvos estão visíveis.
    setTimeout(() => requestAnimationFrame(() => rodarTour(passos || [])), 120);
  };

  if (pagina === 'catalogo') {
    const tourCatalogo = () => {
      try { localStorage.setItem(CHAVE_CATALOGO, '1'); } catch (_) { /* segue */ }
      rodarTour(ROTEIRO_CATALOGO);
    };
    for (const b of document.querySelectorAll('[data-guia-abrir]')) {
      b.addEventListener('click', (ev) => { ev.preventDefault(); tourCatalogo(); });
    }
    // Primeira visita: espera o catálogo e a primeira lâmina aparecerem (até 20 s).
    let jaViu = true;
    try { jaViu = localStorage.getItem(CHAVE_CATALOGO) != null; } catch (_) { /* sem localStorage */ }
    if (!jaViu) {
      const inicio = Date.now();
      const espera = setInterval(() => {
        const pronto = visivel('#grade .lamina-wrap');
        if (pronto || Date.now() - inicio > 20000) {
          clearInterval(espera);
          if (visivel('#catalogo')) tourCatalogo();
        }
      }, 400);
    }
    return { abrir: tourCatalogo };
  }

  const abrir = () => {
    tour?.fechar();
    if (!dialogo) {
      dialogo = montarConvite({
        aoEscolher: comecar,
        aoDispensar: () => { marcarVisitado(null); fecharDialogo(); },
      });
    }
    if (!dialogo.open) dialogo.showModal();
  };

  for (const b of document.querySelectorAll('[data-guia-abrir]')) {
    b.addEventListener('click', (ev) => { ev.preventDefault(); abrir(); });
  }

  if (!jaVisitou()) abrir();

  return { abrir };
}

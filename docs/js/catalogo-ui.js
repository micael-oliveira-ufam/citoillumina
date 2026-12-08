// Controles da barra do catálogo: atalhos "Todas / Para avaliar / Já avaliei",
// painel de filtros, menu "Mais" e o contador de filtros ativos.
//
// Nada aqui filtra lâminas: os controles só mudam o valor dos <select> que o
// catalogo.js já escuta e disparam "change". A lógica de filtro continua lá.

const $ = (s) => document.querySelector(s);

function disparar(el, tipo = 'change') {
  el.dispatchEvent(new Event(tipo, { bubbles: true }));
}

/**
 * Quantos filtros do painel estão "ligados", para o número ao lado do botão
 * Filtros. Recebe a lista de `{ el, padrao, rotulo }`, onde `el` é o <select>
 * e `padrao` é o valor que ele tem quando nada está filtrado.
 *
 * @param {{ el: HTMLSelectElement, padrao: string, rotulo: string }[]} campos
 * @returns {number}
 */
export function contarFiltrosAtivos(campos) {
  // TODO(human): contar os filtros que estão fora do padrão.
  return 0;
}

export function iniciarControlesCatalogo() {
  const minha = $('#filtro-minha');
  const segmento = $('#segmento-minha');
  const abrirFiltros = $('#filtros-abrir');
  const painel = $('#painel-filtros');
  const contador = $('#filtros-ativos');
  const busca = $('#busca');
  if (!minha || !segmento || !abrirFiltros || !painel) return;

  // ---- atalhos "Todas / Para avaliar / Já avaliei" (controlam #filtro-minha)
  const opcoes = [...segmento.querySelectorAll('[data-valor]')];
  const marcarSegmento = () => {
    for (const b of opcoes) {
      const ativo = b.dataset.valor === minha.value;
      b.setAttribute('aria-checked', String(ativo));
      b.tabIndex = ativo ? 0 : -1;
    }
  };
  const escolher = (valor, foco = false) => {
    if (minha.value !== valor) {
      minha.value = valor;
      disparar(minha);
    }
    marcarSegmento();
    if (foco) opcoes.find((b) => b.dataset.valor === valor)?.focus();
  };
  segmento.addEventListener('click', (ev) => {
    const b = ev.target.closest('[data-valor]');
    if (b) escolher(b.dataset.valor);
  });
  // Setas movem a escolha, como num grupo de rádio.
  segmento.addEventListener('keydown', (ev) => {
    if (!['ArrowLeft', 'ArrowRight'].includes(ev.key)) return;
    ev.preventDefault();
    const i = opcoes.findIndex((b) => b.dataset.valor === minha.value);
    const passo = ev.key === 'ArrowRight' ? 1 : -1;
    const proximo = opcoes[(i + passo + opcoes.length) % opcoes.length];
    escolher(proximo.dataset.valor, true);
  });
  minha.addEventListener('change', marcarSegmento);
  marcarSegmento();

  // ---- painel de filtros
  const alternarPainel = (aberto) => {
    painel.hidden = !aberto;
    abrirFiltros.setAttribute('aria-expanded', String(aberto));
    abrirFiltros.classList.toggle('ativo', aberto);
  };
  abrirFiltros.addEventListener('click', () => alternarPainel(painel.hidden));
  $('#filtros-fechar')?.addEventListener('click', () => {
    alternarPainel(false);
    abrirFiltros.focus();
  });

  const campos = [
    { el: $('#filtro-votos'), padrao: 'todas', rotulo: 'Avaliações recebidas' },
    { el: $('#filtro-pasta'), padrao: 'todas', rotulo: 'Minha pasta' },
    { el: $('#filtro-upload'), padrao: 'todas', rotulo: 'Data do cadastro' },
    { el: $('#filtro-lesao'), padrao: 'todas', rotulo: 'Tipo de lesão' },
    { el: $('#ordem'), padrao: 'novos', rotulo: 'Ordenar por' },
  ].filter((c) => c.el);

  const atualizarContador = () => {
    const n = contarFiltrosAtivos(campos) || 0;
    if (contador) {
      contador.hidden = n === 0;
      contador.textContent = String(n);
    }
    abrirFiltros.setAttribute('aria-label', n ? `Filtros (${n} ativo${n > 1 ? 's' : ''})` : 'Filtros');
  };
  painel.addEventListener('change', atualizarContador);
  // O catalogo.js reconstrói as opções de alguns selects ao carregar: recalcula depois.
  setTimeout(atualizarContador, 0);

  $('#filtros-limpar')?.addEventListener('click', () => {
    for (const { el, padrao } of campos) {
      if (el.value !== padrao && !el.disabled) {
        el.value = padrao;
        disparar(el);
      }
    }
    if (busca?.value) {
      busca.value = '';
      disparar(busca, 'input');
    }
    escolher('todas');
    atualizarContador();
  });

  // ---- menu "Mais"
  const menuBtn = $('#menu-mais-btn');
  const menuLista = $('#menu-mais-lista');
  if (menuBtn && menuLista) {
    const fecharMenu = (devolverFoco = false) => {
      menuLista.hidden = true;
      menuBtn.setAttribute('aria-expanded', 'false');
      if (devolverFoco) menuBtn.focus();
    };
    menuBtn.addEventListener('click', () => {
      const abrir = menuLista.hidden;
      menuLista.hidden = !abrir;
      menuBtn.setAttribute('aria-expanded', String(abrir));
      if (abrir) menuLista.querySelector('button')?.focus();
    });
    // Escolher um item executa a ação (o handler do catalogo.js) e fecha o menu.
    menuLista.addEventListener('click', (ev) => {
      if (ev.target.closest('button')) setTimeout(() => fecharMenu(), 0);
    });
    document.addEventListener('click', (ev) => {
      if (!menuLista.hidden && !ev.target.closest('#menu-mais')) fecharMenu();
    });
    document.addEventListener('keydown', (ev) => {
      if (ev.key === 'Escape' && !menuLista.hidden) fecharMenu(true);
    });
  }
}

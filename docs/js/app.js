// Ponto de entrada da página principal: navegação por abas, guia e análise.
import { iniciarPagina } from './comum.js';
import { iniciarNavegacao, irPara } from './navegacao.js?v=4';
import { iniciarAnalise } from './analise.js?v=4';
import { iniciarGuia } from './guia.js?v=2';

iniciarPagina();
iniciarNavegacao();
iniciarGuia({ irPara });
iniciarAnalise({ irPara });

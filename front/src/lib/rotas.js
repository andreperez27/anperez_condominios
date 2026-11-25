/* ============================================================================
   ROTAS — a unica fonte de verdade da navegacao.
   ----------------------------------------------------------------------------
   • O `basename` do React Router tem de bater com o `base` do Vite
     (publicacao em subdiretorio no GitHub Pages).
   • Cada modulo declara: grupo, titulo, rota, permissao (papel) e o estado de
     entrega. Modulo sem implementacao aparece como "em desenvolvimento" — a
     interface NAO simula funcionalidade que nao existe.

   ETAPA A: o menu passou a separar as areas:
     • Visao geral (Dashboard);
     • Entrada de dados (acoes do auditor: Enviar arquivos / Importar lancamentos);
     • Extrato (Consolidado, Analitico e Classificacao);
     • Controle e auditoria (Conciliacao, Pendencias e contas mapeadas).
   Nao ha tela de cadastro nem de convites.
   ========================================================================== */

// Mesma identificacao do `base` do Vite (front/vite.config.js). O GitHub Pages
// e sensivel a caixa: qualquer maiuscula aqui gera 404 em todos os assets.
export const REPO = 'anperez_condominios'

/** Caminho publico do app (producao = subdiretorio do repositorio). */
export const BASENAME =
  import.meta.env.PROD || import.meta.env.MODE === 'production'
    ? `/${REPO}`
    : '/'

/** Grupos da navegacao principal. */
export const GRUPOS = [
  { id: 'visao-geral', titulo: 'Visao geral', icone: 'painel' },
  { id: 'entrada', titulo: 'Entrada de dados', icone: 'download' },
  { id: 'extrato', titulo: 'Extrato', icone: 'financeiro' },
  { id: 'controle', titulo: 'Controle e auditoria', icone: 'controle' },
]

const TODOS_OS_PAPEIS = ['leitor', 'auditor', 'sindico', 'conselho_fiscal']

/**
 * Modulos do sistema.
 *   entrega: 'pronto' | 'em-desenvolvimento'
 *   papeis: quem enxerga o modulo (cosmético — o banco é a autoridade)
 */
export const MODULOS = [
  { id: 'dashboard', grupo: 'visao-geral', titulo: 'Dashboard', rota: '/', icone: 'painel', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
  { id: 'extrato-consolidado', grupo: 'extrato', titulo: 'Consolidado', rota: '/extrato/consolidado', icone: 'financeiro', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
  { id: 'extrato-analitico', grupo: 'extrato', titulo: 'Analítico', rota: '/extrato/analitico', icone: 'lancamentos', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
  { id: 'extrato-classificacao', grupo: 'extrato', titulo: 'Classificação', rota: '/extrato/classificacao', icone: 'controle', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
  { id: 'conciliacao', grupo: 'controle', titulo: 'Conciliação', rota: '/controle/conciliacao', icone: 'controle', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
  { id: 'pendencias', grupo: 'controle', titulo: 'Pendências e cobertura', rota: '/controle/pendencias', icone: 'alerta', entrega: 'pronto', papeis: ['leitor', 'auditor'] },
  { id: 'contas-mapeadas', grupo: 'controle', titulo: 'Contas mapeadas', rota: '/controle/contas-mapeadas', icone: 'financeiro', entrega: 'pronto', papeis: TODOS_OS_PAPEIS },
]

/**
 * Acoes do menu que NAO navegam: abrem um modal do Layout. Ficam fora de
 * MODULOS porque nao tem rota nem entram em ROTAS_PROTEGIDAS.
 */
export const ACOES = [
  { id: 'enviar-arquivos', grupo: 'entrada', titulo: 'Enviar arquivos', acao: 'enviar-arquivos', icone: 'download', papeis: ['auditor'] },
  { id: 'importar-lancamentos', grupo: 'entrada', titulo: 'Importar lançamentos', acao: 'importar-lancamentos', icone: 'financeiro', papeis: ['auditor'] },
]

/** Rotas que exigem sessao (o resto redireciona para /login). */
export const ROTAS_PROTEGIDAS = MODULOS.map((m) => m.rota)

/**
 * Rotas publicas do fluxo de Auth. Precisam ser listadas a parte dos modulos
 * do menu: nao aparecem na navegacao e NAO podem ser protegidas pelo gate de
 * sessao - e exatamente o retorno do e-mail que CRIA a sessao.
 */
export const ROTAS_DE_LINK_AUTH = ['/auth/callback', '/redefinir-senha']

export const ROTAS_PUBLICAS_AUTH = [
  '/login',
  '/sem-vinculo',
  ...ROTAS_DE_LINK_AUTH,
]

export function moduloPorRota(rota) {
  return MODULOS.find((m) => m.rota === rota) || null
}

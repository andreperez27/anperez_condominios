/* ============================================================================
   ROTAS — a unica fonte de verdade da navegacao.
   ----------------------------------------------------------------------------
   • O `basename` do React Router tem de bater com o `base` do Vite
     (publicacao em subdiretorio no GitHub Pages).
   • Cada modulo declara: grupo, titulo, rota, permissao (papel) e o estado de
     entrega. Modulo sem implementacao aparece como "em desenvolvimento" —
     a interface NAO simula funcionalidade que nao existe.
   ========================================================================== */

export const REPO = 'Anperez_condominios'

/** Caminho publico do app (producao = subdiretorio do repositorio). */
export const BASENAME =
  import.meta.env.PROD || import.meta.env.MODE === 'production'
    ? `/${REPO}`
    : '/'

/** Grupos da navegacao principal. */
export const GRUPOS = [
  { id: 'visao-geral', titulo: 'Visao geral', icone: 'painel' },
  { id: 'financeiro', titulo: 'Financeiro', icone: 'financeiro' },
  { id: 'controle', titulo: 'Controle e auditoria', icone: 'controle' },
  { id: 'gestao', titulo: 'Gestao', icone: 'gestao' },
  { id: 'administracao', titulo: 'Administracao', icone: 'administracao' },
]

/**
 * Modulos do sistema.
 *   entrega: 'pronto' | 'em-desenvolvimento'
 *   papeis: quem enxerga o modulo (cosmético — o banco é a autoridade)
 */
export const MODULOS = [
  { id: 'dashboard', grupo: 'visao-geral', titulo: 'Dashboard', rota: '/', icone: 'painel', entrega: 'pronto', papeis: ['leitor', 'auditor', 'sindico', 'conselho_fiscal'] },
  { id: 'relatorios', grupo: 'visao-geral', titulo: 'Relatorios', rota: '/relatorios', icone: 'lancamentos', entrega: 'em-desenvolvimento', papeis: ['auditor'] },

  { id: 'lancamentos', grupo: 'financeiro', titulo: 'Lancamentos', rota: '/financeiro/lancamentos', icone: 'lancamentos', entrega: 'em-desenvolvimento', papeis: ['auditor', 'sindico', 'conselho_fiscal'] },
  { id: 'receitas', grupo: 'financeiro', titulo: 'Receitas', rota: '/financeiro/receitas', icone: 'financeiro', entrega: 'em-desenvolvimento', papeis: ['leitor', 'auditor'] },
  { id: 'despesas', grupo: 'financeiro', titulo: 'Despesas', rota: '/financeiro/despesas', icone: 'financeiro', entrega: 'em-desenvolvimento', papeis: ['leitor', 'auditor'] },
  { id: 'extratos', grupo: 'financeiro', titulo: 'Extratos e balancetes', rota: '/financeiro/extratos', icone: 'financeiro', entrega: 'em-desenvolvimento', papeis: ['leitor', 'auditor'] },

  { id: 'conciliacao', grupo: 'controle', titulo: 'Conciliacao', rota: '/controle/conciliacao', icone: 'controle', entrega: 'pronto', papeis: ['leitor', 'auditor', 'sindico', 'conselho_fiscal'] },
  { id: 'pendencias', grupo: 'controle', titulo: 'Pendencias e cobertura', rota: '/controle/pendencias', icone: 'alerta', entrega: 'em-desenvolvimento', papeis: ['leitor', 'auditor'] },
  { id: 'auditoria', grupo: 'controle', titulo: 'Auditoria', rota: '/controle/auditoria', icone: 'controle', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
  { id: 'importacao', grupo: 'controle', titulo: 'Importacao de documentos', rota: '/controle/importacao', icone: 'download', entrega: 'em-desenvolvimento', papeis: ['auditor'] },

  { id: 'unidades', grupo: 'gestao', titulo: 'Unidades', rota: '/gestao/unidades', icone: 'condominio', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
  { id: 'fundos', grupo: 'gestao', titulo: 'Fundos', rota: '/gestao/fundos', icone: 'gestao', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
  { id: 'fornecedores', grupo: 'gestao', titulo: 'Fornecedores', rota: '/gestao/fornecedores', icone: 'gestao', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
  { id: 'contratos', grupo: 'gestao', titulo: 'Contratos', rota: '/gestao/contratos', icone: 'gestao', entrega: 'em-desenvolvimento', papeis: ['auditor'] },

  { id: 'configuracoes', grupo: 'administracao', titulo: 'Configuracoes', rota: '/administracao/configuracoes', icone: 'administracao', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
  { id: 'convites', grupo: 'administracao', titulo: 'Convites', rota: '/administracao/convites', icone: 'usuario', entrega: 'em-desenvolvimento', papeis: ['auditor'] },
]

/** Rotas que exigem sessao (o resto redireciona para /login). */
export const ROTAS_PROTEGIDAS = MODULOS.map((m) => m.rota)

export function moduloPorRota(rota) {
  return MODULOS.find((m) => m.rota === rota) || null
}

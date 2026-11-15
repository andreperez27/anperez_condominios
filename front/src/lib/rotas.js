/* ============================================================================
   ROTAS — a unica fonte de verdade da navegacao.
   ----------------------------------------------------------------------------
   • O `basename` do React Router tem de bater com o `base` do Vite
     (publicacao em subdiretorio no GitHub Pages).
   • Cada modulo declara: grupo, titulo, rota, permissao (papel) e o estado de
     entrega. Modulo sem implementacao aparece como "em desenvolvimento" — a
     interface NAO simula funcionalidade que nao existe.

   ETAPA C: o menu ficou com o que existe de verdade:
     • Dashboard;
     • Conciliação (onde ficam Lançamentos e Transferências internas);
     • Pendências e cobertura (o checklist dos documentos de cada mês).
   Nao ha tela de cadastro nem de convites.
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
  { id: 'controle', titulo: 'Controle e auditoria', icone: 'controle' },
]

/**
 * Modulos do sistema.
 *   entrega: 'pronto' | 'em-desenvolvimento'
 *   papeis: quem enxerga o modulo (cosmético — o banco é a autoridade)
 */
export const MODULOS = [
  { id: 'dashboard', grupo: 'visao-geral', titulo: 'Dashboard', rota: '/', icone: 'painel', entrega: 'pronto', papeis: ['leitor', 'auditor', 'sindico', 'conselho_fiscal'] },
  { id: 'conciliacao', grupo: 'controle', titulo: 'Conciliação', rota: '/controle/conciliacao', icone: 'controle', entrega: 'pronto', papeis: ['leitor', 'auditor', 'sindico', 'conselho_fiscal'] },
  { id: 'pendencias', grupo: 'controle', titulo: 'Pendências e cobertura', rota: '/controle/pendencias', icone: 'alerta', entrega: 'pronto', papeis: ['leitor', 'auditor'] },
]

/** Rotas que exigem sessao (o resto redireciona para /login). */
export const ROTAS_PROTEGIDAS = MODULOS.map((m) => m.rota)

export function moduloPorRota(rota) {
  return MODULOS.find((m) => m.rota === rota) || null
}

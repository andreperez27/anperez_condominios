import { supabase } from './supabaseClient.js'

/* ============================================================================
   API — casca fina sobre o PostgREST.
   ----------------------------------------------------------------------------
   REGRAS (do backend, respeitadas aqui):
   • O front NUNCA le tabela de detalhe: so `v_*` agregadas e RPCs `fn_*`.
   • Colunas EXPLICITAS em todo select — nunca `select=*` (uma coluna nova
     nao entra no navegador sem revisao).
   • `limite`/`offset` sempre nas listas; ordenacao no servidor.
   • Erro 403 e 404 sao INDISTINGUIVEIS para o usuario: a mensagem e a mesma.
   • A mensagem de erro NUNCA e o texto cru do Postgres: ela traduz um
     conjunto conhecido de recusas (por papel) e, para o resto, devolve uma
     frase generica que nao revela se o registro existe.
   ========================================================================== */

export class ErroApi extends Error {
  constructor(mensagem, { status = 0, codigo = null, causa = null } = {}) {
    super(mensagem)
    this.name = 'ErroApi'
    this.status = status
    this.codigo = codigo
    this.causa = causa
  }
}

/**
 * Recusas conhecidas do backend, traduzidas para o usuario.
 * A ordem importa: a primeira que casar vence.
 */
const RECUSAS_CONHECIDAS = [
  {
    teste: /somente auditor reconcilia/i,
    texto: 'Somente o auditor deste condominio pode executar a conciliacao.',
  },
  {
    teste: /somente auditor transiciona pendencia/i,
    texto: 'Somente o auditor deste condominio pode resolver pendencias.',
  },
  {
    teste: /sem acesso ao condominio/i,
    texto: 'Voce nao tem acesso a este condominio.',
  },
  {
    teste: /granularidade .* nao permitida/i,
    texto: 'Seu papel nao permite este nivel de detalhe.',
  },
  {
    teste: /pendencia nao esta em aberto/i,
    texto: 'A pendencia ja foi resolvida ou nao esta mais em aberto.',
  },
  {
    teste: /transicao de status invalida/i,
    texto: 'Situacao de pendencia invalida.',
  },
  {
    teste: /sem politica de visibilidade/i,
    texto: 'Este condominio ainda nao tem politica de visibilidade configurada.',
  },
  // B.2B — contas mapeadas
  {
    teste: /sem permissão para administrar contas mapeadas/i,
    texto: 'Somente o sindico ou o auditor deste condominio pode administrar contas mapeadas.',
  },
  {
    teste: /código já cadastrado/i,
    texto: 'Ja existe uma conta mapeada com este codigo neste condominio.',
  },
  {
    teste: /apelido já associado/i,
    texto: 'Este apelido ja esta associado a outra conta ativa neste condominio.',
  },
  {
    teste: /identificação já associada|chave da identificação já está ativa/i,
    texto: 'Esta identificacao ja esta associada a outra conta ativa neste condominio.',
  },
  {
    teste: /código e descrição originais são obrigatórios|identificação, código e descrição originais são obrigatórios/i,
    texto: 'Codigo, descricao e identificacao originais sao obrigatorios.',
  },
  {
    teste: /conta associada não está ativa|conta ativa não encontrada/i,
    texto: 'A conta escolhida nao esta ativa neste condominio.',
  },
  {
    teste: /fundo informado não pertence|rubrica informada não pertence/i,
    texto: 'O fundo ou a rubrica informada nao pertence a este condominio.',
  },
  // Aprovacao de staging (importacao separada da efetivacao)
  {
    teste: /somente auditor pode aprovar importacao/i,
    texto: 'Somente o auditor deste condominio pode aprovar a importacao.',
  },
  {
    teste: /ids de staging de outra importacao/i,
    texto: 'Há registros de outra importacao nesta aprovacao — operacao bloqueada.',
  },
  {
    teste: /fonte de importacao com erro/i,
    texto: 'A fonte esta com erro e nao pode ser aprovada.',
  },
  // E6.7.7 — promoção e rejeição de staging
  {
    teste: /somente auditor pode rejeitar staging/i,
    texto: 'Somente o auditor deste condominio pode rejeitar itens de staging.',
  },
  {
    teste: /lista de ids de staging vazia/i,
    texto: 'Selecione ao menos um item antes de rejeitar.',
  },
  {
    teste: /sem permissao para promover|nao_autorizado/i,
    texto: 'Voce nao tem permissao para promover este processamento.',
  },
]

/** Mensagem neutra (a UI nunca revela se o registro existe). */
export function mensagemDeErro(erro) {
  if (!erro) return 'Nao foi possivel carregar os dados.'

  const status = Number(erro.status || erro.code || erro.codigo || 0)
  const bruto = erro.message || erro.causa?.message || ''

  // 1) recusas conhecidas (por papel/regra) — traducao fiel
  for (const recusa of RECUSAS_CONHECIDAS) {
    if (recusa.teste.test(bruto)) return recusa.texto
  }

  // 2) sessao
  if (status === 401) return 'Sua sessao expirou. Entre novamente.'

  // 3) permissao e inexistencia: a MESMA mensagem (nao revela existencia)
  if (status === 403 || status === 404 || status === 42501 || status === 'PGRST301') {
    return 'Voce nao tem permissao para esta operacao neste condominio.'
  }

  // 4) demais: frase generica
  return 'Nao foi possivel carregar os dados agora.'
}

/** Le uma view agregada com colunas explicitas. */
export async function lerView(view, colunas, { condominioId, filtros = {}, limite = 1000, offset = 0, ordem } = {}) {
  let query = supabase.from(view).select(colunas)
  if (condominioId) query = query.eq('condominio_id', condominioId)
  for (const [coluna, valor] of Object.entries(filtros)) {
    if (valor === null || valor === undefined || valor === '') continue
    query = query.eq(coluna, valor)
  }
  if (ordem) query = query.order(ordem.coluna, { ascending: ordem.ascendente !== false })
  query = query.range(offset, offset + limite - 1)
  const { data, error } = await query
  if (error) {
    throw new ErroApi(mensagemDeErro(error), {
      status: error.status || error.code,
      codigo: error.code,
      causa: error,
    })
  }
  return data || []
}

/**
 * Chama uma RPC (sempre com o condominio ativo).
 * O retorno e o que a funcao DEVOLVEU — quem chama precisa conferir o
 * resultado funcional, nao apenas a ausencia de erro.
 */
export async function chamarRpc(nome, argumentos = {}) {
  const { data, error } = await supabase.rpc(nome, argumentos)
  if (error) {
    throw new ErroApi(mensagemDeErro(error), {
      status: error.status || error.code,
      codigo: error.code,
      causa: error,
    })
  }
  return data
}

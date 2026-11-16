/* ============================================================================
   ENVIO DE DOCUMENTOS — as transformacoes puras do painel de envio (ETAPA F2).
   ----------------------------------------------------------------------------
   O painel (PainelEnvioDocumentos.jsx) calcula o SHA-256 no navegador ANTES
   de enviar qualquer coisa; o arquivo e' identificado pelo conteudo, nunca
   pelo nome. Estas funcoes NAO falam com o banco nem com o Storage — elas sao
   puras para serem testaveis sem Supabase.
   ========================================================================== */

export const TAMANHO_MAXIMO = 20 * 1024 * 1024 // 20 MB

/** `true` quando o navegador tem crypto.subtle segura (HTTPS ou localhost).
    Em HTTP na rede local ela NAO existe — o painel deve avisar em vez de
    falhar em silencio (ajuste 7 do usuario). */
export function cryptoDisponivel(janela) {
  const alvo = janela ?? (typeof window !== 'undefined' ? window : undefined)
  return Boolean(alvo && alvo.isSecureContext && alvo.crypto && alvo.crypto.subtle)
}

/** Le o arquivo como ArrayBuffer (navegadores sem File.arrayBuffer, como o
    Safari antigo e os ambientes de teste, usam FileReader). */
export function lerComoArrayBuffer(arquivo) {
  if (typeof arquivo?.arrayBuffer === 'function') {
    return arquivo.arrayBuffer()
  }
  return new Promise((resolve, reject) => {
    const leitor = new FileReader()
    leitor.onload = () => resolve(leitor.result)
    leitor.onerror = () => reject(new Error('não foi possível ler o arquivo'))
    leitor.readAsArrayBuffer(arquivo)
  })
}

/** O SHA-256 do arquivo, em hex minusculas (usa a crypto do navegador). */
export async function sha256EmHex(arquivo) {
  if (!cryptoDisponivel()) {
    throw new Error('o envio exige conexão segura')
  }
  const buffer = await lerComoArrayBuffer(arquivo)
  const digest = await crypto.subtle.digest('SHA-256', buffer)
  return paraHex(new Uint8Array(digest))
}

export function paraHex(bytes) {
  let hex = ''
  for (const b of bytes) {
    hex += b.toString(16).padStart(2, '0')
  }
  return hex
}

/** A extensao em minusculas, sem o ponto. '' quando nao houver. */
export function extensaoDoNome(nome) {
  const texto = String(nome || '')
  const indice = texto.lastIndexOf('.')
  if (indice < 0 || indice === texto.length - 1) return ''
  return texto.slice(indice + 1).toLowerCase()
}

/** O caminho deterministico do objeto no bucket:
    {condominio}/{AAAA-MM}/{tipo}/{sha256}.{extensao} */
export function montarCaminho(condominioId, periodo, tipo, hash, extensao) {
  return `${condominioId}/${periodo}/${tipo}/${hash}.${extensao}`
}

/** Valida o arquivo para o campo (extensao permitida + tamanho).
    Devolve null (arquivo ok) ou um objeto com codigo e mensagem em pt-BR. */
export function validarArquivo({ nome, tamanho }, extensoesPermitidas = []) {
  const extensao = extensaoDoNome(nome)
  const aceitas = new Set(
    (extensoesPermitidas || []).map((e) => String(e).toLowerCase()),
  )
  if (!extensao || !aceitas.has(extensao)) {
    const lista = [...aceitas].join(', ').toUpperCase()
    return {
      codigo: 'extensao',
      mensagem: `formato não aceito para este documento — envie um arquivo ${lista}`,
    }
  }
  if (Number(tamanho) === 0) {
    return { codigo: 'vazio', mensagem: 'o arquivo está vazio' }
  }
  if (Number(tamanho) > TAMANHO_MAXIMO) {
    return {
      codigo: 'tamanho',
      mensagem: 'o arquivo excede o limite de 20 MB',
    }
  }
  return null
}

/** Tamanho em texto curto (KiB/MiB). */
export function formatarTamanho(bytes) {
  const n = Number(bytes || 0)
  if (n < 1024) return `${n} B`
  if (n < 1024 * 1024) return `${(n / 1024).toFixed(0)} KB`
  return `${(n / (1024 * 1024)).toFixed(1)} MB`
}

/** O mes seguinte ao ultimo mes COM DADOS ("AAAA-MM"). O grafico de evolucao
    tem uma entrada por competencia; o padrao do seletor do envio e o mes
    seguinte ao ultimo com dados. Se nao houver dados, devolve o mes atual. */
export function mesSeguinte(periodo /* "AAAA-MM" */) {
  const [ano, mes] = String(periodo).split('-').map(Number)
  if (!ano || !mes) return periodo
  const data = new Date(Date.UTC(ano, mes - 1 + 1, 1))
  return `${data.getUTCFullYear()}-${String(data.getUTCMonth() + 1).padStart(2, '0')}`
}

export function mesCorrente() {
  const agora = new Date()
  return `${agora.getFullYear()}-${String(agora.getMonth() + 1).padStart(2, '0')}`
}

/** O periodo padrao do painel de envio: o mes seguinte ao ultimo com dados.
    `evolucaoSaldo` tem uma entrada por competencia (cronologica). */
export function periodoPadrao(evolucaoSaldo) {
  const entradas = (evolucaoSaldo || [])
    .map((e) => ({ ano: Number(e.ano), mes: Number(e.mes) }))
    .filter((e) => e.ano && e.mes)
  if (entradas.length === 0) return mesCorrente()
  entradas.sort((a, b) => (a.ano === b.ano ? a.mes - b.mes : a.ano - b.ano))
  const ultimo = entradas[entradas.length - 1]
  return mesSeguinte(`${ultimo.ano}-${String(ultimo.mes).padStart(2, '0')}`)
}

/** AAAA-MM a partir de ano/mes (do objeto que o `SeletorCompetencia` usa
    indiretamente, ou da lista de competencias). */
export function paraPeriodo(ano, mes) {
  return `${ano}-${String(mes).padStart(2, '0')}`
}

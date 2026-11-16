/* XHR para o Storage com PROGRESSO REAL (supabase-js nao expoe eventos de
   progresso de upload). Envia com o token da sessao — a policy decide.
   x-upsert: false — nunca substitui um objeto existente: se ja existe, o
   front trata como sucesso (o caminho e deterministico pelo hash). */

export class ErroUpload extends Error {
  constructor(mensagem, { status = 0, jaExiste = false } = {}) {
    super(mensagem)
    this.name = 'ErroUpload'
    this.status = status
    this.jaExiste = jaExiste
  }
}

/**
 * Envia para o bucket `documentos`. Devolve { status, jaExiste }.
 * `aoProgresso(percentual 0..100)` e chamado a cada evento.
 */
export function enviarObjeto({
  url, // VITE_SUPABASE_URL
  anonKey, // VITE_SUPABASE_ANON_KEY
  token, // access_token da sessao
  caminho, // {condominio}/{AAAA-MM}/{tipo}/{sha256}.{ext}
  arquivo, // File
  aoProgresso,
}) {
  return new Promise((resolve, reject) => {
    const xhr = new XMLHttpRequest()
    xhr.open('POST', `${url}/storage/v1/object/documentos/${caminho}`)
    xhr.setRequestHeader('Authorization', `Bearer ${token}`)
    xhr.setRequestHeader('apikey', anonKey)
    xhr.setRequestHeader('Content-Type', arquivo.type || 'application/octet-stream')
    xhr.setRequestHeader('x-upsert', 'false')

    if (xhr.upload && typeof xhr.upload.addEventListener === 'function') {
      xhr.upload.addEventListener('progress', (evento) => {
        if (evento.lengthComputable && aoProgresso) {
          aoProgresso(Math.round((evento.loaded / evento.total) * 100))
        }
      })
    }

    xhr.addEventListener('load', () => {
      if (xhr.status >= 200 && xhr.status < 300) {
        resolve({ status: xhr.status, jaExiste: false })
        return
      }
      // "ja existe" = sucesso idempotente para o reenvio (o caminho e
      // deterministico pelo hash — o objeto e' o mesmo arquivo).
      const corpo = xhr.responseText || ''
      const duplicado =
        xhr.status === 409 ||
        /duplicate|already exists|KeyAlreadyExists/i.test(corpo)
      if (duplicado) {
        resolve({ status: xhr.status, jaExiste: true })
        return
      }
      reject(
        new ErroUpload(
          'não foi possível enviar o arquivo agora. Tente novamente.',
          { status: xhr.status },
        ),
      )
    })
    xhr.addEventListener('error', () =>
      reject(
        new ErroUpload('não foi possível enviar o arquivo agora. Verifique a conexão e tente novamente.', { status: 0 }),
      ),
    )
    xhr.send(arquivo)
  })
}

/* Erro de documento invalido: a leitura nao pode continuar sem inventar. */
export class DocumentoInvalidoError extends Error {
  readonly codigo: string
  readonly detalhe: string

  constructor(codigo: string, detalhe: string) {
    super(detalhe)
    this.name = 'DocumentoInvalidoError'
    this.codigo = codigo
    this.detalhe = detalhe
  }
}

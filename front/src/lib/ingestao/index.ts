/** API pública do extrator textual de PDF (P2.5c). */
export {
  extrairTextoPdf,
  mapearParaRegistroExtracao,
  VERSAO_EXTRATOR,
} from './extrairTextoPdf'
export {
  reconhecerOcr,
  mapearOcrParaRegistroExtracao,
  VERSAO_OCR,
} from './reconhecerOcr'
export type {
  EstadoExtracaoPdf,
  EstadoPaginaTexto,
  FontePdf,
  MetadadosPaginaTexto,
  OpcoesExtracaoPdf,
  PaginaTextoExtraida,
  ProgressoExtracaoPdf,
  RegistroExtracaoParaPersistencia,
  ResultadoExtracaoPdf,
} from './tipos'
export type {
  EstadoOcr,
  EstadoPaginaOcr,
  ImagemPagina,
  OpcoesOcr,
  PaginaOcrResultado,
  ProgressoOcr,
  RegistroOcrParaPersistencia,
  ResultadoOcr,
} from './tiposOcr'

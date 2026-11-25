/**
 * API publica do motor de reconhecimento documental.
 *
 * P2.1: tipos + normalizacao.
 * P2.2: extracao deterministica de referencias (sem banco, sem vinculo).
 * P2.3: correspondencia com documentos candidatos em memoria (sem persistencia).
 *
 * Os modulos de persistencia e revisao humana entram em fases posteriores.
 */
export { normalizarReferencia, contemReferencia } from './normalizar';
export { extrairReferencias } from './extrair';
export { corresponderReferencias } from './corresponder';
export { reconhecerDocumentos } from './reconhecer';
export {
  ESTADOS_ANALISE,
  estadoExigeRevisaoHumana,
  derivarEstadoFinal,
} from './estados';
export { PADROES, REGEX_NUMERO_ISOLADO } from './padroes';
export type { PadraoExtracao } from './padroes';
export type {
  TipoDocumental,
  EstadoReconhecimento,
  EstadoAnalise,
  MotivoInvalido,
  ReferenciaDocumentalOriginal,
  ReferenciaNormalizada,
  DadosContextoReferencia,
  CampoEvidencia,
  DirecaoEvidencia,
  EvidenciaCorrespondencia,
  ResultadoNormalizacao,
  ErroNormalizacao,
  ReferenciaExtraida,
  MotivoDescarte,
  CandidatoDescartado,
  ResultadoExtracao,
  DocumentoCandidato,
  ContextoCorrespondencia,
  Divergencia,
  CompatibilidadeCandidato,
  AvaliacaoCandidato,
  AnaliseReferencia,
  ResultadoCorrespondencia,
  ResultadoReconhecimento,
} from './tipos';

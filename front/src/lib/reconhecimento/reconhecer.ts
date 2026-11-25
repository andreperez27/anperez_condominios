/**
 * Orquestrador do reconhecimento documental (P2.3 — E5.9).
 *
 * Fluxo puro e determinístico:
 *   histórico → extrairReferencias() → corresponderReferencias()
 *
 * Sem consulta a banco, sem persistência, sem vínculo. O histórico é
 * preservado integralmente dentro do resultado da extração.
 */
import { corresponderReferencias } from './corresponder';
import { extrairReferencias } from './extrair';
import type {
  ContextoCorrespondencia,
  DocumentoCandidato,
  ResultadoReconhecimento,
} from './tipos';

/**
 * Executa extração + correspondência em uma única chamada.
 *
 * `documentos === undefined` apenas identifica as referências; um array
 * (mesmo vazio) executa a comparação.
 */
export function reconhecerDocumentos(
  historico: string | null | undefined,
  documentos?: readonly DocumentoCandidato[],
  contexto: Omit<ContextoCorrespondencia, 'historicoOriginal'> = {},
): ResultadoReconhecimento {
  const extracao = extrairReferencias(historico);

  const correspondencia = corresponderReferencias(extracao.referencias, documentos, {
    ...contexto,
    historicoOriginal: extracao.historicoOriginal,
  });

  return { extracao, correspondencia };
}

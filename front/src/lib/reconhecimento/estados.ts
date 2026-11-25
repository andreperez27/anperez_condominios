/**
 * Estados da correspondencia documental (P2.3 — E5.9).
 *
 * O motor NUNCA confirma vinculo. O estado `AGUARDANDO_CONFIRMACAO_HUMANA`
 * sinaliza que a analise tecnica nao basta para decidir sozinha.
 */
import type { EstadoAnalise, EstadoReconhecimento } from './tipos';

/** Os sete estados analiticos (sem o estado de revisao humana). */
export const ESTADOS_ANALISE: readonly EstadoAnalise[] = [
  'REFERENCIA_IDENTIFICADA',
  'DOCUMENTO_ENCONTRADO',
  'CORRESPONDENCIA_PROVAVEL',
  'MULTIPLOS_CANDIDATOS',
  'DOCUMENTO_NAO_ENCONTRADO',
  'REFERENCIA_AMBIGUA',
  'REFERENCIA_INVALIDA_INSUFICIENTE',
];

/**
 * Estados que exigem decisao humana antes de qualquer avanco.
 * `DOCUMENTO_ENCONTRADO` nao entra aqui: ainda assim, nunca vira vinculo.
 */
export function estadoExigeRevisaoHumana(estado: EstadoAnalise): boolean {
  return (
    estado === 'CORRESPONDENCIA_PROVAVEL' ||
    estado === 'MULTIPLOS_CANDIDATOS' ||
    estado === 'REFERENCIA_AMBIGUA'
  );
}

/**
 * Estado final apresentado: estados ambiguos/parciais viram
 * `AGUARDANDO_CONFIRMACAO_HUMANA`; os demais permanecem como estao.
 */
export function derivarEstadoFinal(estado: EstadoAnalise): EstadoReconhecimento {
  return estadoExigeRevisaoHumana(estado) ? 'AGUARDANDO_CONFIRMACAO_HUMANA' : estado;
}

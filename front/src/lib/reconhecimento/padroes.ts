/**
 * Padroes de reconhecimento de referencias documentais (P2.2 — E5.8).
 *
 * Cada padrao casa o PREFIXO + numero (+ exercicio opcional) sobre o texto
 * ORIGINAL, preservando os indices da ocorrencia. A normalizacao continua a
 * cargo de `normalizarReferencia` (P2.1) — nao ha segunda implementacao.
 *
 * Regras anti-falso-positivo:
 *  - exige prefixo reconhecido (numero isolado nunca vira referencia);
 *  - boletos exigem 5 a 12 digitos (mesmo comportamento do leitorExtrato);
 *  - "NF" exige separador ou digito logo apos, para nao casar dentro de NF-e/NFS-e.
 */
import type { TipoDocumental } from './tipos';

/** Estrutura de um padrao de extracao. */
export interface PadraoExtracao {
  /** Tipo documental que o padrao reconhece. */
  readonly tipo: TipoDocumental;
  /** Prioridade na resolucao de sobreposicoes (maior vence). */
  readonly prioridade: number;
  /** Regex global (cada match vira uma ocorrencia). */
  readonly regex: RegExp;
  /** Indice do grupo que contem o numero. */
  readonly grupoNumero: number;
  /** Indice do grupo que contem o exercicio, quando existir. */
  readonly grupoExercicio?: number;
}

/**
 * Sufixo comum dos padroes que aceitam numero + "/exercicio" opcional.
 * Aceita 2 ou 4 digitos de exercicio, com espacos tolerados.
 */
const EXERCICIO = String.raw`(?:\s*\/\s*(\d{2}|\d{4}))?\b`;

/** Lista de padroes, do mais especifico para o mais generico. */
export const PADROES: readonly PadraoExtracao[] = [
  // NFS-e (Nota Fiscal de Servicos Eletronica) — exige o "S".
  {
    tipo: 'NFSE',
    prioridade: 100,
    regex: new RegExp(String.raw`\bNF\s*-?\s*S\s*-?\s*E\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // NF-e (Nota Fiscal Eletronica) — SEM o "S"; categoria distinta de NFS-e.
  {
    tipo: 'NFE',
    prioridade: 99,
    regex: new RegExp(String.raw`\bNF\s*-?\s*E\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // "Num. Doc:" — forma mais longa, antes de "Doc:".
  {
    tipo: 'DOC_GENERICO',
    prioridade: 95,
    regex: new RegExp(String.raw`\bNUM\.?\s*DOC\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // "Doc:" generico.
  {
    tipo: 'DOC_GENERICO',
    prioridade: 90,
    regex: new RegExp(String.raw`\bDOC\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // Contrato.
  {
    tipo: 'CONTRATO',
    prioridade: 80,
    regex: new RegExp(String.raw`\bCONTRATO\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // Ordem de servico (OS / Ordem de Servico).
  {
    tipo: 'ORDEM_SERVICO',
    prioridade: 75,
    regex: new RegExp(
      String.raw`\b(?:ORDEM\s+DE\s+SERVICO|OS)\b\s*[:.]?\s*(\d+)${EXERCICIO}`,
      'gi',
    ),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // Recibo (REC / RECIBO).
  {
    tipo: 'RECIBO',
    prioridade: 70,
    regex: new RegExp(String.raw`\bREC(?:IBO)?\b\s*[:.]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // Nota fiscal — exige digito/separador logo apos "NF" (nao casa em NFS-e).
  {
    tipo: 'NF',
    prioridade: 60,
    regex: new RegExp(String.raw`\bNF(?=\s|[-.:]|\d)\s*[-.:]?\s*(\d+)${EXERCICIO}`, 'gi'),
    grupoNumero: 1,
    grupoExercicio: 2,
  },
  // Boleto — mesmo comportamento do leitorExtrato (5 a 12 digitos).
  {
    tipo: 'BOLETO',
    prioridade: 50,
    regex: /\b(?:RB|CB)\.\s*(\d{5,12})\b/gi,
    grupoNumero: 1,
  },
];

/** Regex de candidatos numericos isolados (4+ digitos) para rastreabilidade. */
export const REGEX_NUMERO_ISOLADO = /\b\d{4,}\b/g;

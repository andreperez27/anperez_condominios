/**
 * Normalizacao de identificadores documentais (P2.1 — E5.7).
 *
 * Funcoes PURAS e testaveis. Nao consulta banco, nao cria vinculos, nao
 * classifica. Preserva integralmente o texto original.
 *
 * Regra de ouro (E5.6.1): uma sequencia numerica so e candidata a referencia
 * quando casada com PREFIXO reconhecido. Numeros isolados sem prefixo NAO
 * geram referencia.
 */
import { normalizarTexto } from '../leitorExtrato.js';
import type {
  MotivoInvalido,
  ReferenciaDocumentalOriginal,
  ReferenciaNormalizada,
  ResultadoNormalizacao,
  TipoDocumental,
} from './tipos';

/** Prefixos reconhecidos e o tipo documental correspondente. */
// SEM ancoras: o prefixo pode aparecer no meio do historico
// (ex.: "ISS NF 38580 VEDRAGA", "PAGAMENTO NF00244/25").
const PREFIXOS: ReadonlyArray<{ readonly regex: RegExp; readonly tipo: TipoDocumental }> = [
  // NFS-e (Nota Fiscal de Servicos Eletronica) — exige o "S". Apos a remocao
  // controlada de separadores, "NFS-e" vira "NFS E". O regex tambem aceita
  // hifens, pois `contemReferencia` nao remove separadores.
  { regex: /\bNF\s*-?\s*S\s*-?\s*E\b/i, tipo: 'NFSE' },
  // NF-e (Nota Fiscal Eletronica) — SEM o "S"; categoria distinta de NFS-e.
  { regex: /\bNF\s*-?\s*E\b/i, tipo: 'NFE' },
  // NF pode ser seguida de digitos sem espaco ("NF00244/25") — sem \b no fim.
  { regex: /\bNF(?=\s|\d|-|$)/i, tipo: 'NF' },
  { regex: /\bREC(?:IBO)?\b/i, tipo: 'RECIBO' },
  { regex: /\b(?:RB|CB)\./i, tipo: 'BOLETO' },
  { regex: /\bCONTRATO\b/i, tipo: 'CONTRATO' },
  { regex: /\b(?:OS|ORDEM\s+DE\s+SERVICO)\b/i, tipo: 'ORDEM_SERVICO' },
  // "Num. Doc:" vira "NUM DOC" apos a remoção de pontos e dois-pontos.
  { regex: /\bNUM\s+DOC\b/i, tipo: 'DOC_GENERICO' },
  { regex: /\bDOC\b/i, tipo: 'DOC_GENERICO' },
];

/**
 * Extrai uma referencia de um trecho de historico.
 *
 * O texto original e preservado em `textoOriginal`. A normalizacao de espacos
 * e separadores e CONTROLADA: so hifenes, pontos e espacos ao redor do numero
 * sao aceitos como separadores. Zeros a esquerda do numero sao PRESERVADOS.
 */
export function normalizarReferencia(
  textoRecebido: string,
  posicaoHistorico: number = 0,
): ResultadoNormalizacao {
  const textoOriginal = String(textoRecebido ?? '');
  const bruto = textoOriginal.trim();

  if (bruto === '') {
    return invalido(textoOriginal, posicaoHistorico, 'ENTRADA_VAZIA', 'entrada vazia');
  }

  // Normalizar separadores de forma controlada, sem alterar o texto original.
  // Ex.: "NF-00244/25" -> "NF 00244/25"; "Num. Doc: 1415" -> "NUM DOC 1415".
  let semSeparadores = bruto
    .replace(/\s+/g, ' ')
    .replace(/\s*[:]\s*/g, ' ')
    .replace(/\s*[-]\s*/g, ' ')
    .replace(/\s*\.\s*/g, ' ')
    .replace(/\s+/g, ' ')
    .trim();

  // Caso especial RB./CB.: o ponto faz parte do prefixo e ja foi removido acima.
  // Reintroduzir para casar com o prefixo de boleto.
  if (/^(RB|CB)\s/i.test(semSeparadores)) {
    semSeparadores = semSeparadores.replace(/^(RB|CB)\s/i, '$1.');
  }

  const match = identificarPrefixo(semSeparadores);
  if (match === null) {
    return invalido(
      textoOriginal,
      posicaoHistorico,
      'TIPO_NAO_RECONHECIDO',
      'sem prefixo documental reconhecido',
    );
  }

  const { tipo } = match;
  // O prefixo pode aparecer no MEIO do historico (ex.: "ISS NF 38580 VEDRAGA").
  const resto = semSeparadores.slice(match.inicio + match.comprimento).trim();

  // O contexto depois da referencia (fornecedor, descricao) NAO faz parte da
  // normalizacao — sera tratado pelo extrator (P2.2). Capturamos apenas os
  // primeiros tokens numericos: [serie] numero[/exercicio].
  const tokensNumericos = resto.match(/\d+|\/\s*\d{2,4}/g) ?? [];
  if (tokensNumericos.length === 0) {
    return invalido(
      textoOriginal,
      posicaoHistorico,
      'PREFIXO_SEM_NUMERO',
      'nenhum numero apos o prefixo',
    );
  }

  let numeroTexto = tokensNumericos[0]!;
  let exercicioBruto: string | undefined;
  if (tokensNumericos.length >= 2) {
    const primeiroExercicio = tokensNumericos.find((token) => token.includes('/'));
    if (primeiroExercicio !== undefined) {
      exercicioBruto = primeiroExercicio.replace('/', '').trim();
    }
  }

  // Serie eventual ("1 00244" -> serie "1", numero "00244").
  let serieBruta: string | undefined;
  if (tokensNumericos.length >= 2 && exercicioBruto === undefined) {
    serieBruta = tokensNumericos[0];
    numeroTexto = tokensNumericos[1]!;
  }

  const numeroBruto = numeroTexto;
  if (!/^\d+$/.test(numeroBruto)) {
    const motivo: MotivoInvalido =
      numeroBruto === '' ? 'PREFIXO_SEM_NUMERO' : 'NUMERO_NAO_NUMERICO';
    return invalido(textoOriginal, posicaoHistorico, motivo, `numero invalido: "${numeroBruto}"`);
  }

  let exercicio: number | undefined;
  if (exercicioBruto !== undefined) {
    const ano = normalizarExercicio(exercicioBruto);
    if (ano === null) {
      return invalido(
        textoOriginal,
        posicaoHistorico,
        'EXERCICIO_INVALIDO',
        `exercicio invalido: "${exercicioBruto}"`,
      );
    }
    exercicio = ano;
  }

  const original: ReferenciaDocumentalOriginal = {
    textoOriginal,
    posicaoHistorico,
    tipoDetectado: tipo,
    numeroBruto,
    ...(serieBruta !== undefined ? { serieBruta } : {}),
    ...(exercicioBruto !== undefined ? { exercicioBruto } : {}),
  };

  const serie = serieBruta !== undefined ? serieBruta : undefined;
  const chave = montarChave(tipo, numeroBruto, serie, exercicio);

  const normalizada: ReferenciaNormalizada = {
    tipo,
    numero: numeroBruto, // zeros a esquerda PRESERVADOS
    ...(serie !== undefined ? { serie } : {}),
    ...(exercicio !== undefined ? { exercicio } : {}),
    chave,
  };

  return { sucesso: true, original, normalizada };
}

/** Identifica o prefixo em qualquer posicao e devolve tipo, comprimento e inicio. */
function identificarPrefixo(
  texto: string,
): { readonly tipo: TipoDocumental; readonly comprimento: number; readonly inicio: number } | null {
  for (const { regex, tipo } of PREFIXOS) {
    // Busca em qualquer posicao: o prefixo pode vir apos "ISS ", "PAGAMENTO ", etc.
    const achado = regex.exec(texto);
    if (achado !== null) {
      return { tipo, comprimento: achado[0].length, inicio: achado.index };
    }
  }
  return null;
}

/** Converte exercicio de 2 ou 4 digitos para ano completo. */
function normalizarExercicio(valor: string): number | null {
  if (/^\d{4}$/.test(valor)) {
    const ano = Number(valor);
    return ano >= 1900 && ano <= 2100 ? ano : null;
  }
  if (/^\d{2}$/.test(valor)) {
    const ano = 2000 + Number(valor);
    return ano <= 2100 ? ano : null;
  }
  return null;
}

/** Monta chave estavel: tipo|serie|numero|exercicio (numero intacto). */
function montarChave(
  tipo: TipoDocumental,
  numero: string,
  serie: string | undefined,
  exercicio: number | undefined,
): string {
  const partes: string[] = [tipo];
  if (serie !== undefined) partes.push(`S${serie}`);
  partes.push(`N${numero}`);
  if (exercicio !== undefined) partes.push(`A${exercicio}`);
  return partes.join('|');
}

/** Construtor de resultado invalido (motivo controlado). */
function invalido(
  textoOriginal: string,
  posicaoHistorico: number,
  motivo: MotivoInvalido,
  detalhe: string,
): ResultadoNormalizacao {
  return {
    sucesso: false,
    original: {
      textoOriginal,
      posicaoHistorico,
      tipoDetectado: 'INDETERMINADO',
      numeroBruto: '',
    },
    motivo,
    detalhe,
  };
}

/**
 * Verifica se um trecho contem prefixo documental reconhecido.
 * Util para o extrator (P2.2) sem duplicar as regras de prefixo.
 */
export function contemReferencia(texto: string): boolean {
  const normalizado = normalizarTexto(texto);
  return PREFIXOS.some(({ regex }) => regex.test(normalizado));
}

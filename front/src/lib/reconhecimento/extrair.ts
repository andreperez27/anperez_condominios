/**
 * Extrator deterministico de referencias documentais (P2.2 — E5.8).
 *
 * Le o historico ORIGINAL, identifica ocorrencias com prefixo reconhecido e
 * devolve um objeto independente. O historico nunca e alterado: cada
 * referencia guarda o trecho exato e os indices no texto de origem.
 *
 * NAO consulta banco, NAO cria vinculo, NAO faz correspondencia documental.
 */
import { normalizarTexto } from '../leitorExtrato.js';
import { normalizarReferencia } from './normalizar';
import { PADROES, REGEX_NUMERO_ISOLADO } from './padroes';
import type {
  CandidatoDescartado,
  MotivoDescarte,
  MotivoInvalido,
  ReferenciaExtraida,
  ResultadoExtracao,
  TipoDocumental,
} from './tipos';

/** Ocorrencia bruta de um padrao, antes da normalizacao. */
interface MatchBruto {
  readonly tipo: TipoDocumental;
  readonly prioridade: number;
  readonly inicio: number;
  readonly fim: number;
  readonly textoOriginal: string;
}

/**
 * Extrai todas as referencias documentais de um historico.
 *
 * Funcao pura e deterministica. Historico nulo/vazio devolve resultado vazio.
 */
export function extrairReferencias(historico: string | null | undefined): ResultadoExtracao {
  const texto = String(historico ?? '');

  if (texto === '') {
    return { historicoOriginal: texto, referencias: [], descartados: [] };
  }

  const aceitos = selecionarSemSobreposicao(coletarMatches(texto));
  const { referencias, descartados: descartadosDePadrao } = construirReferencias(aceitos);
  const descartadosNumericos = coletarDescartadosNumericos(texto, referencias, descartadosDePadrao);

  const descartados = [...descartadosDePadrao, ...descartadosNumericos].sort(
    (a, b) => a.posicaoInicial - b.posicaoInicial,
  );

  return { historicoOriginal: texto, referencias, descartados };
}

/** Coleta as ocorrencias de todos os padroes (regex criada por chamada). */
function coletarMatches(texto: string): MatchBruto[] {
  const matches: MatchBruto[] = [];

  for (const padrao of PADROES) {
    const regex = new RegExp(padrao.regex.source, padrao.regex.flags);
    let achado: RegExpExecArray | null;

    while ((achado = regex.exec(texto)) !== null) {
      const inicio = achado.index;
      const fim = inicio + achado[0].length;

      // Seguranca contra match vazio (nunca avanca o lastIndex sozinho).
      if (fim <= inicio) {
        regex.lastIndex += 1;
        continue;
      }

      matches.push({
        tipo: padrao.tipo,
        prioridade: padrao.prioridade,
        inicio,
        fim,
        textoOriginal: achado[0],
      });
    }
  }

  return matches;
}

/** Resolve sobreposicoes por prioridade e devolve em ordem de aparicao. */
function selecionarSemSobreposicao(matches: MatchBruto[]): MatchBruto[] {
  const ordenados = [...matches].sort(
    (a, b) => b.prioridade - a.prioridade || a.inicio - b.inicio || b.fim - a.fim,
  );

  const aceitos: MatchBruto[] = [];
  for (const candidato of ordenados) {
    const sobrepoe = aceitos.some(
      (aceito) => candidato.inicio < aceito.fim && aceito.inicio < candidato.fim,
    );
    if (!sobrepoe) aceitos.push(candidato);
  }

  return aceitos.sort((a, b) => a.inicio - b.inicio);
}

/** Normaliza cada ocorrencia aceita; falhas viram candidatos descartados. */
function construirReferencias(aceitos: MatchBruto[]): {
  referencias: ReferenciaExtraida[];
  descartados: CandidatoDescartado[];
} {
  const referencias: ReferenciaExtraida[] = [];
  const descartados: CandidatoDescartado[] = [];

  for (const match of aceitos) {
    const resultado = normalizarReferencia(match.textoOriginal, match.inicio);

    if (resultado.sucesso) {
      referencias.push({
        // O tipo vem da normalizacao (fonte unica), que concorda com o padrao.
        tipo: resultado.normalizada.tipo,
        textoOriginal: match.textoOriginal,
        posicaoInicial: match.inicio,
        posicaoFinal: match.fim,
        normalizada: resultado.normalizada,
      });
    } else {
      descartados.push({
        textoOriginal: match.textoOriginal,
        posicaoInicial: match.inicio,
        posicaoFinal: match.fim,
        motivo: mapearMotivo(resultado.motivo),
      });
    }
  }

  return { referencias, descartados };
}

/** Converte motivo da normalizacao em motivo de descarte. */
function mapearMotivo(motivo: MotivoInvalido): MotivoDescarte {
  return motivo === 'PREFIXO_SEM_NUMERO' ? 'PREFIXO_SEM_NUMERO' : 'NUMERO_INVALIDO';
}

/**
 * Numero isolado (sem prefixo) NAO e referencia — registra como descartado
 * para rastreabilidade, classificando o contexto.
 */
function coletarDescartadosNumericos(
  texto: string,
  referencias: ReferenciaExtraida[],
  descartadosDePadrao: CandidatoDescartado[],
): CandidatoDescartado[] {
  const ocupados: Array<readonly [number, number]> = [
    ...referencias.map((r) => [r.posicaoInicial, r.posicaoFinal] as const),
    ...descartadosDePadrao.map((d) => [d.posicaoInicial, d.posicaoFinal] as const),
  ];

  const regex = new RegExp(REGEX_NUMERO_ISOLADO.source, 'g');
  const resultado: CandidatoDescartado[] = [];
  let achado: RegExpExecArray | null;

  while ((achado = regex.exec(texto)) !== null) {
    const inicio = achado.index;
    const fim = inicio + achado[0].length;
    if (ocupados.some(([i, f]) => inicio < f && i < fim)) continue;

    resultado.push({
      textoOriginal: achado[0],
      posicaoInicial: inicio,
      posicaoFinal: fim,
      motivo: classificarContexto(texto, inicio, fim),
    });
  }

  return resultado;
}

/** Classifica o contexto de um numero isolado. */
function classificarContexto(texto: string, inicio: number, fim: number): MotivoDescarte {
  // Data: o numero esta dentro de "dd/mm/aaaa" ou "dd/mm/aa".
  const janelaInicio = Math.max(0, inicio - 6);
  const janela = texto.slice(janelaInicio, Math.min(texto.length, fim + 1));
  const data = /\d{1,2}\/\d{1,2}\/\d{2,4}/.exec(janela);
  if (data !== null) {
    const dataInicio = janelaInicio + data.index;
    const dataFim = dataInicio + data[0].length;
    if (inicio >= dataInicio && fim <= dataFim) return 'DATA';
  }

  const antes = texto.slice(Math.max(0, inicio - 16), inicio);
  const depois = texto.slice(fim, Math.min(texto.length, fim + 4));
  const antesNormal = normalizarTexto(antes);

  if (/R\$\s*$/.test(antesNormal)) return 'VALOR_MONETARIO';
  if (/^\s*,\d{2}\b/.test(depois)) return 'VALOR_MONETARIO';
  if (/PARCELA\s*$/.test(antesNormal)) return 'PARCELA';
  if (/(?:UNID|UNIDADE|CODIGO|COD)\s*\.?\s*$/.test(antesNormal)) return 'CODIGO_FINANCEIRO';

  return 'SEM_PREFIXO_DOCUMENTAL';
}

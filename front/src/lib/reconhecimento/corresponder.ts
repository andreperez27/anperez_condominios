/**
 * Motor determinístico de correspondência documental (P2.3 — E5.9).
 *
 * Compara referências extraídas (P2.2) com documentos candidatos fornecidos
 * EM MEMÓRIA pelo chamador. Não consulta banco, Storage ou rede; não persiste
 * nada; NUNCA confirma vínculo — a decisão é humana.
 *
 * Regras centrais:
 *  - número isolado, valor isolado, fornecedor isolado ou data isolada NÃO
 *    confirmam correspondência;
 *  - correspondência exata exige número + tipo compatíveis e ao menos uma
 *    segunda evidência independente (fornecedor, valor ou data);
 *  - referência curta (≤ 2 dígitos significativos) exige fornecedor E valor;
 *  - ambiguidades e divergências são explicitadas, nunca escondidas;
 *  - a contagem de evidências é técnica, não é probabilidade.
 */
import { normalizarTexto } from '../leitorExtrato.js';
import { derivarEstadoFinal, estadoExigeRevisaoHumana } from './estados';
import type {
  AnaliseReferencia,
  AvaliacaoCandidato,
  CampoEvidencia,
  ContextoCorrespondencia,
  Divergencia,
  DocumentoCandidato,
  EstadoAnalise,
  EvidenciaCorrespondencia,
  ReferenciaExtraida,
  ResultadoCorrespondencia,
} from './tipos';

/** Tolerância monetária para considerar valores iguais (R$ 0,01). */
const TOLERANCIA_VALOR = 0.01;

/** Comprimento mínimo do fornecedor normalizado para busca no histórico. */
const MIN_FORNECEDOR = 4;

/**
 * Compara referências com os documentos candidatos fornecidos.
 *
 * `documentos === undefined` significa "nenhum conjunto foi disponibilizado":
 * a referência fica apenas identificada. `documentos === []` significa
 * "consultei o conjunto vazio": o documento não foi encontrado.
 */
export function corresponderReferencias(
  referencias: readonly ReferenciaExtraida[],
  documentos?: readonly DocumentoCandidato[],
  contexto: ContextoCorrespondencia = {},
): ResultadoCorrespondencia {
  const analises = referencias.map((referencia) =>
    analisarReferencia(referencia, documentos, contexto),
  );

  return {
    analises,
    totalReferencias: analises.length,
    exigemRevisaoHumana: analises.filter((a) => a.exigeRevisaoHumana).length,
    vinculoConfirmado: false,
  };
}

/** Analisa uma única referência. */
function analisarReferencia(
  referencia: ReferenciaExtraida,
  documentos: readonly DocumentoCandidato[] | undefined,
  contexto: ContextoCorrespondencia,
): AnaliseReferencia {
  const evidenciasBase = evidenciasDaReferencia(referencia);

  if (documentos === undefined) {
    return montarAnalise({
      referencia,
      estadoAnalise: 'REFERENCIA_IDENTIFICADA',
      evidencias: evidenciasBase,
      justificativa:
        'Referência identificada no histórico; nenhum conjunto de documentos foi fornecido para comparação.',
    });
  }

  if (digitosSignificativos(referencia.normalizada.numero) < 2) {
    return montarAnalise({
      referencia,
      estadoAnalise: 'REFERENCIA_INVALIDA_INSUFICIENTE',
      evidencias: evidenciasBase,
      justificativa:
        'Número com menos de 2 dígitos significativos: insuficiente para uma busca confiável.',
    });
  }

  const unicos = deduplicarDocumentos(documentos);
  const avaliacoes = unicos
    .map(({ documento, equivalentes }) =>
      avaliarCandidato(referencia, documento, equivalentes, contexto),
    )
    .filter((avaliacao): avaliacao is AvaliacaoCandidato => avaliacao !== null);

  const exatosCompativeis = avaliacoes.filter(
    (a) => a.numeroExato && a.tipoCompativel,
  );
  const similaresCompativeis = avaliacoes.filter(
    (a) => !a.numeroExato && a.tipoCompativel,
  );

  const idsCandidatos = new Set(avaliacoes.map((a) => a.documento.id));
  const indicativosIsolados = coletarIndicativosIsolados(unicos, idsCandidatos, contexto);

  const tiposDistintosPorNumero = new Set(
    avaliacoes.filter((a) => a.numeroExato).map((a) => a.documento.tipo),
  );

  // Referência genérica ("Doc:") que casa com mais de um tipo: ambígua.
  if (referencia.normalizada.tipo === 'DOC_GENERICO' && tiposDistintosPorNumero.size >= 2) {
    return montarAnalise({
      referencia,
      estadoAnalise: 'REFERENCIA_AMBIGUA',
      evidencias: evidenciasBase,
      candidatos: avaliacoes,
      indicativosIsolados,
      justificativa: `Referência genérica casa com ${tiposDistintosPorNumero.size} tipos documentais distintos; é necessário contexto adicional.`,
    });
  }

  let estadoAnalise: EstadoAnalise;

  if (exatosCompativeis.length >= 2) {
    estadoAnalise = 'MULTIPLOS_CANDIDATOS';
  } else if (exatosCompativeis.length === 1) {
    estadoAnalise =
      exatosCompativeis[0]!.compatibilidade === 'EXATA'
        ? 'DOCUMENTO_ENCONTRADO'
        : 'CORRESPONDENCIA_PROVAVEL';
  } else if (similaresCompativeis.some((a) => a.compatibilidade === 'PROVAVEL')) {
    estadoAnalise = 'CORRESPONDENCIA_PROVAVEL';
  } else {
    estadoAnalise = 'DOCUMENTO_NAO_ENCONTRADO';
  }

  return montarAnalise({
    referencia,
    estadoAnalise,
    evidencias: evidenciasBase,
    candidatos: avaliacoes,
    indicativosIsolados,
    justificativa: justificarEstado(estadoAnalise, exatosCompativeis),
  });
}

/** Monta o objeto final, derivando estado e revisão humana. */
function montarAnalise(dados: {
  readonly referencia: ReferenciaExtraida;
  readonly estadoAnalise: EstadoAnalise;
  readonly evidencias: readonly EvidenciaCorrespondencia[];
  readonly candidatos?: readonly AvaliacaoCandidato[];
  readonly indicativosIsolados?: readonly EvidenciaCorrespondencia[];
  readonly justificativa: string;
}): AnaliseReferencia {
  const candidatos = dados.candidatos ?? [];
  const divergencias = candidatos.flatMap((c) => c.divergencias);
  const camposAusentes = campoUnicos(
    candidatos.flatMap((c) => c.camposAusentes),
  );

  return {
    referencia: dados.referencia,
    estado: derivarEstadoFinal(dados.estadoAnalise),
    estadoAnalise: dados.estadoAnalise,
    candidatos,
    evidencias: dados.evidencias,
    divergencias,
    indicativosIsolados: dados.indicativosIsolados ?? [],
    camposAusentes,
    justificativa: dados.justificativa,
    exigeRevisaoHumana: estadoExigeRevisaoHumana(dados.estadoAnalise),
    vinculoConfirmado: false,
  };
}

/** Evidências da própria referência extraída (não são comparação). */
function evidenciasDaReferencia(
  referencia: ReferenciaExtraida,
): EvidenciaCorrespondencia[] {
  const { normalizada } = referencia;
  const evidencias: EvidenciaCorrespondencia[] = [
    {
      campo: 'numero',
      origem: 'historico',
      confianca: 'ALTA',
      direcao: 'FAVORAVEL',
      detalhe: 'número extraído do histórico',
      valorReferencia: normalizada.numero,
      independente: false,
    },
    {
      campo: 'tipo',
      origem: 'historico',
      confianca: 'ALTA',
      direcao: 'INFORMATIVA',
      detalhe: 'tipo declarado pela referência',
      valorReferencia: normalizada.tipo,
      independente: false,
    },
  ];

  if (normalizada.serie !== undefined) {
    evidencias.push({
      campo: 'serie',
      origem: 'historico',
      confianca: 'MEDIA',
      direcao: 'INFORMATIVA',
      detalhe: 'série declarada pela referência',
      valorReferencia: normalizada.serie,
      independente: false,
    });
  }

  if (normalizada.exercicio !== undefined) {
    evidencias.push({
      campo: 'exercicio',
      origem: 'historico',
      confianca: 'MEDIA',
      direcao: 'INFORMATIVA',
      detalhe: 'exercício declarado pela referência',
      valorReferencia: String(normalizada.exercicio),
      independente: false,
    });
  }

  return evidencias;
}

/** Avalia um documento candidato que tenha número exato ou equivalente. */
function avaliarCandidato(
  referencia: ReferenciaExtraida,
  documento: DocumentoCandidato,
  equivalentes: readonly string[],
  contexto: ContextoCorrespondencia,
): AvaliacaoCandidato | null {
  const numeroReferencia = referencia.normalizada.numero;
  const numeroDocumento = documento.numero.trim();
  const numeroExato = numeroDocumento === numeroReferencia;
  const numeroSimilar =
    !numeroExato &&
    digitosNormalizados(numeroDocumento) !== '' &&
    digitosNormalizados(numeroDocumento) === digitosNormalizados(numeroReferencia);

  if (!numeroExato && !numeroSimilar) return null;

  const tipoCompativel = referencia.normalizada.tipo === documento.tipo;
  const evidencias: EvidenciaCorrespondencia[] = [];
  const divergencias: Divergencia[] = [];
  const camposAusentes: CampoEvidencia[] = [];

  evidencias.push({
    campo: 'numero',
    origem: 'documento',
    confianca: numeroExato ? 'ALTA' : 'BAIXA',
    direcao: 'FAVORAVEL',
    detalhe: numeroExato
      ? 'número idêntico ao da referência'
      : 'representação numérica equivalente (zeros à esquerda)',
    valorReferencia: numeroReferencia,
    valorDocumento: numeroDocumento,
    independente: false,
  });

  if (tipoCompativel) {
    evidencias.push({
      campo: 'tipo',
      origem: 'documento',
      confianca: 'ALTA',
      direcao: 'FAVORAVEL',
      detalhe: 'tipo documental compatível',
      valorReferencia: referencia.normalizada.tipo,
      valorDocumento: documento.tipo,
      independente: false,
    });
  } else {
    evidencias.push({
      campo: 'tipo',
      origem: 'documento',
      confianca: 'ALTA',
      direcao: 'CONTRARIA',
      detalhe: 'tipo documental incompatível',
      valorReferencia: referencia.normalizada.tipo,
      valorDocumento: documento.tipo,
      independente: false,
    });
    divergencias.push({
      documentoId: documento.id,
      campo: 'tipo',
      valorReferencia: referencia.normalizada.tipo,
      valorDocumento: documento.tipo,
      detalhe: 'tipo documental incompatível',
    });
  }

  const fornecedor = compararFornecedor(documento, contexto);
  if (fornecedor !== null) {
    evidencias.push(fornecedor.evidencia);
    if (fornecedor.evidencia.direcao === 'CONTRARIA') {
      divergencias.push({
        documentoId: documento.id,
        campo: 'fornecedor',
        valorReferencia: fornecedor.evidencia.valorReferencia ?? '',
        valorDocumento: fornecedor.evidencia.valorDocumento ?? '',
        detalhe: fornecedor.evidencia.detalhe,
      });
    }
  }
  if (fornecedor === null || fornecedor.evidencia.direcao === 'AUSENTE') {
    camposAusentes.push('fornecedor');
  }

  const valor = compararValor(documento, contexto);
  evidencias.push(valor);
  if (valor.direcao === 'CONTRARIA') {
    divergencias.push({
      documentoId: documento.id,
      campo: 'valor',
      valorReferencia: valor.valorReferencia ?? '',
      valorDocumento: valor.valorDocumento ?? '',
      detalhe: valor.detalhe,
    });
  }
  if (valor.direcao === 'AUSENTE') camposAusentes.push('valor');

  const data = compararData(documento, contexto);
  evidencias.push(data);
  if (data.direcao === 'CONTRARIA') {
    divergencias.push({
      documentoId: documento.id,
      campo: 'data',
      valorReferencia: data.valorReferencia ?? '',
      valorDocumento: data.valorDocumento ?? '',
      detalhe: data.detalhe,
    });
  }
  if (data.direcao === 'AUSENTE') camposAusentes.push('data');

  const exercicio = compararExercicio(referencia, documento);
  if (exercicio !== null) {
    evidencias.push(exercicio);
    if (exercicio.direcao === 'CONTRARIA') {
      divergencias.push({
        documentoId: documento.id,
        campo: 'exercicio',
        valorReferencia: exercicio.valorReferencia ?? '',
        valorDocumento: exercicio.valorDocumento ?? '',
        detalhe: exercicio.detalhe,
      });
    }
  }

  const serie = compararSerie(referencia, documento);
  if (serie !== null) {
    evidencias.push(serie);
    if (serie.direcao === 'CONTRARIA') {
      divergencias.push({
        documentoId: documento.id,
        campo: 'serie',
        valorReferencia: serie.valorReferencia ?? '',
        valorDocumento: serie.valorDocumento ?? '',
        detalhe: serie.detalhe,
      });
    }
  }

  const favoraveisIndependentes = evidencias.filter(
    (e) => e.direcao === 'FAVORAVEL' && e.independente,
  ).length;
  const contrariasIndependentes = evidencias.filter(
    (e) => e.direcao === 'CONTRARIA' && e.independente,
  ).length;
  const fornecedorFavoravel = evidencias.some(
    (e) => e.campo === 'fornecedor' && e.direcao === 'FAVORAVEL',
  );
  const valorFavoravel = evidencias.some(
    (e) => e.campo === 'valor' && e.direcao === 'FAVORAVEL',
  );
  const referenciaCurta = digitosSignificativos(numeroReferencia) <= 2;

  let compatibilidade: AvaliacaoCandidato['compatibilidade'];
  if (!tipoCompativel) {
    compatibilidade = 'INCOMPATIVEL';
  } else if (!numeroExato) {
    compatibilidade = fornecedorFavoravel ? 'PROVAVEL' : 'INCOMPATIVEL';
  } else {
    const requisitosMinimos = referenciaCurta
      ? fornecedorFavoravel && valorFavoravel
      : favoraveisIndependentes >= 1;
    compatibilidade =
      requisitosMinimos && contrariasIndependentes === 0 ? 'EXATA' : 'PROVAVEL';
  }

  return {
    documento,
    documentosEquivalentes: equivalentes,
    numeroExato,
    tipoCompativel,
    evidencias,
    divergencias,
    camposAusentes: campoUnicos(camposAusentes),
    evidenciasIndependentes: favoraveisIndependentes,
    compatibilidade,
    justificativa: justificarCandidato(
      compatibilidade,
      numeroExato,
      referenciaCurta,
      fornecedorFavoravel,
      valorFavoravel,
      favoraveisIndependentes,
      contrariasIndependentes,
      divergencias,
    ),
  };
}

/** Compara fornecedor do documento com contexto/histórico. */
function compararFornecedor(
  documento: DocumentoCandidato,
  contexto: ContextoCorrespondencia,
): { readonly evidencia: EvidenciaCorrespondencia } | null {
  const fornecedorDocumento = normalizarFornecedor(documento.fornecedor);
  if (fornecedorDocumento === undefined) return null;

  const fornecedorContexto = normalizarFornecedor(contexto.fornecedor);
  if (fornecedorContexto !== undefined) {
    if (fornecedorContexto === fornecedorDocumento) {
      return {
        evidencia: {
          campo: 'fornecedor',
          origem: 'documento',
          confianca: 'ALTA',
          direcao: 'FAVORAVEL',
          detalhe: 'fornecedor idêntico ao contexto',
          valorReferencia: contexto.fornecedor,
          valorDocumento: documento.fornecedor,
          independente: true,
        },
      };
    }
    if (contemTexto(fornecedorContexto, fornecedorDocumento)) {
      return {
        evidencia: {
          campo: 'fornecedor',
          origem: 'documento',
          confianca: 'MEDIA',
          direcao: 'FAVORAVEL',
          detalhe: 'fornecedor contido no contexto',
          valorReferencia: contexto.fornecedor,
          valorDocumento: documento.fornecedor,
          independente: true,
        },
      };
    }
    return {
      evidencia: {
        campo: 'fornecedor',
        origem: 'documento',
        confianca: 'ALTA',
        direcao: 'CONTRARIA',
        detalhe: 'fornecedor divergente do contexto',
        valorReferencia: contexto.fornecedor,
        valorDocumento: documento.fornecedor,
        independente: true,
      },
    };
  }

  const historico =
    contexto.historicoOriginal !== undefined
      ? normalizarTexto(contexto.historicoOriginal)
      : '';

  if (historico !== '' && fornecedorDocumento.length >= MIN_FORNECEDOR) {
    return {
      evidencia: {
        campo: 'fornecedor',
        origem: 'historico',
        confianca: 'MEDIA',
        direcao: historico.includes(fornecedorDocumento) ? 'FAVORAVEL' : 'AUSENTE',
        detalhe: historico.includes(fornecedorDocumento)
          ? 'fornecedor do documento presente no histórico'
          : 'fornecedor do documento ausente do histórico',
        valorDocumento: documento.fornecedor,
        independente: true,
      },
    };
  }

  return {
    evidencia: {
      campo: 'fornecedor',
      origem: 'regra',
      confianca: 'BAIXA',
      direcao: 'AUSENTE',
      detalhe: 'sem fornecedor de referência disponível',
      valorDocumento: documento.fornecedor,
      independente: false,
    },
  };
}

/** Compara valor do documento com o contexto. */
function compararValor(
  documento: DocumentoCandidato,
  contexto: ContextoCorrespondencia,
): EvidenciaCorrespondencia {
  const valorReferencia = contexto.valor;
  const valorDocumento = documento.valor;

  if (
    typeof valorReferencia !== 'number' ||
    typeof valorDocumento !== 'number' ||
    !Number.isFinite(valorReferencia) ||
    !Number.isFinite(valorDocumento)
  ) {
    return {
      campo: 'valor',
      origem: 'regra',
      confianca: 'BAIXA',
      direcao: 'AUSENTE',
      detalhe: 'valor ausente no contexto ou no documento',
      independente: false,
    };
  }

  const iguais = Math.abs(valorReferencia - valorDocumento) <= TOLERANCIA_VALOR + 1e-9;
  return {
    campo: 'valor',
    origem: 'documento',
    confianca: 'ALTA',
    direcao: iguais ? 'FAVORAVEL' : 'CONTRARIA',
    detalhe: iguais ? 'valor compatível (tolerância R$ 0,01)' : 'valor divergente',
    valorReferencia: formatarValor(valorReferencia),
    valorDocumento: formatarValor(valorDocumento),
    independente: true,
  };
}

/** Compara data de emissão do documento com a data do lançamento. */
function compararData(
  documento: DocumentoCandidato,
  contexto: ContextoCorrespondencia,
): EvidenciaCorrespondencia {
  const dataDocumento = partesData(documento.dataEmissao);
  const dataLancamento = partesData(contexto.dataLancamento);

  if (dataDocumento === null || dataLancamento === null) {
    return {
      campo: 'data',
      origem: 'regra',
      confianca: 'BAIXA',
      direcao: 'AUSENTE',
      detalhe: 'data ausente ou fora do formato ISO',
      independente: false,
    };
  }

  const mesmoDia =
    dataDocumento.ano === dataLancamento.ano &&
    dataDocumento.mes === dataLancamento.mes &&
    dataDocumento.dia === dataLancamento.dia;
  const mesmoMes =
    dataDocumento.ano === dataLancamento.ano && dataDocumento.mes === dataLancamento.mes;

  return {
    campo: 'data',
    origem: 'documento',
    confianca: mesmoDia ? 'ALTA' : 'MEDIA',
    direcao: mesmoDia || mesmoMes ? 'FAVORAVEL' : 'CONTRARIA',
    detalhe: mesmoDia
      ? 'data idêntica à do lançamento'
      : mesmoMes
        ? 'data no mesmo mês do lançamento'
        : 'data em mês divergente',
    valorReferencia: contexto.dataLancamento,
    valorDocumento: documento.dataEmissao,
    independente: true,
  };
}

/** Compara exercício quando ambos os lados declararam. */
function compararExercicio(
  referencia: ReferenciaExtraida,
  documento: DocumentoCandidato,
): EvidenciaCorrespondencia | null {
  if (
    referencia.normalizada.exercicio === undefined ||
    documento.exercicio === undefined
  ) {
    return null;
  }

  const iguais = referencia.normalizada.exercicio === documento.exercicio;
  return {
    campo: 'exercicio',
    origem: 'documento',
    confianca: 'BAIXA',
    direcao: iguais ? 'FAVORAVEL' : 'CONTRARIA',
    detalhe: iguais ? 'exercício compatível' : 'exercício divergente',
    valorReferencia: String(referencia.normalizada.exercicio),
    valorDocumento: String(documento.exercicio),
    independente: false,
  };
}

/** Compara série quando ambos os lados declararam. */
function compararSerie(
  referencia: ReferenciaExtraida,
  documento: DocumentoCandidato,
): EvidenciaCorrespondencia | null {
  const serieReferencia = referencia.normalizada.serie;
  const serieDocumento = documento.serie;
  if (serieReferencia === undefined || serieDocumento === undefined) return null;

  const iguais = normalizarTexto(serieReferencia) === normalizarTexto(serieDocumento);
  return {
    campo: 'serie',
    origem: 'documento',
    confianca: 'BAIXA',
    direcao: iguais ? 'FAVORAVEL' : 'CONTRARIA',
    detalhe: iguais ? 'série compatível' : 'série divergente',
    valorReferencia: serieReferencia,
    valorDocumento: serieDocumento,
    independente: false,
  };
}

/** Coincidências de valor/fornecedor em documentos sem número compatível. */
function coletarIndicativosIsolados(
  documentos: readonly { readonly documento: DocumentoCandidato }[],
  idsCandidatos: ReadonlySet<string>,
  contexto: ContextoCorrespondencia,
): EvidenciaCorrespondencia[] {
  const indicativos: EvidenciaCorrespondencia[] = [];

  for (const { documento } of documentos) {
    if (idsCandidatos.has(documento.id)) continue;

    const fornecedor = compararFornecedor(documento, contexto);
    if (fornecedor !== null && fornecedor.evidencia.direcao === 'FAVORAVEL') {
      indicativos.push({
        ...fornecedor.evidencia,
        direcao: 'INFORMATIVA',
        detalhe: `coincidência isolada de fornecedor (documento ${documento.id}) — insuficiente sem número compatível`,
      });
    }

    const valor = compararValor(documento, contexto);
    if (valor.direcao === 'FAVORAVEL') {
      indicativos.push({
        ...valor,
        direcao: 'INFORMATIVA',
        detalhe: `coincidência isolada de valor (documento ${documento.id}) — insuficiente sem número compatível`,
      });
    }
  }

  return indicativos;
}

/** Justificativa legível do estado global. */
function justificarEstado(
  estado: EstadoAnalise,
  exatos: readonly AvaliacaoCandidato[],
): string {
  switch (estado) {
    case 'DOCUMENTO_ENCONTRADO':
      return `Documento compatível por número e tipo, com ${exatos[0]!.evidenciasIndependentes} evidência(s) independente(s) favorável(is). Nenhum vínculo é criado automaticamente.`;
    case 'CORRESPONDENCIA_PROVAVEL':
      if (exatos.length === 1) {
        return 'Número e tipo compatíveis, mas falta uma segunda evidência independente ou há divergência registrada. Requer confirmação humana.';
      }
      return 'Número apenas numericamente equivalente com fornecedor compatível. Requer confirmação humana.';
    case 'MULTIPLOS_CANDIDATOS':
      return `${exatos.length} documentos compatíveis por número e tipo; a escolha exige decisão humana.`;
    case 'DOCUMENTO_NAO_ENCONTRADO':
      return 'Nenhum documento com número compatível foi encontrado. Coincidências isoladas de valor/fornecedor não confirmam correspondência.';
    case 'REFERENCIA_AMBIGUA':
      return 'A referência admite mais de um tipo documental; contexto adicional é necessário.';
    case 'REFERENCIA_INVALIDA_INSUFICIENTE':
      return 'A referência não reúne dados suficientes para uma busca confiável.';
    case 'REFERENCIA_IDENTIFICADA':
      return 'Referência identificada; comparação não executada.';
  }
}

/** Justificativa legível de um candidato. */
function justificarCandidato(
  compatibilidade: AvaliacaoCandidato['compatibilidade'],
  numeroExato: boolean,
  referenciaCurta: boolean,
  fornecedorFavoravel: boolean,
  valorFavoravel: boolean,
  favoraveis: number,
  contrarias: number,
  divergencias: readonly Divergencia[],
): string {
  if (compatibilidade === 'INCOMPATIVEL') {
    if (divergencias.some((d) => d.campo === 'tipo')) {
      return 'Tipo documental incompatível; não pode ser tratado como correspondência.';
    }
    return 'Número apenas numericamente equivalente e sem fornecedor compatível.';
  }

  if (compatibilidade === 'EXATA') {
    return `Número e tipo compatíveis, com ${favoraveis} evidência(s) independente(s) favorável(is).`;
  }

  const motivos: string[] = [];
  if (referenciaCurta) {
    motivos.push(
      `referência curta exige fornecedor e valor (fornecedor: ${fornecedorFavoravel ? 'compatível' : 'ausente/divergente'}, valor: ${valorFavoravel ? 'compatível' : 'ausente/divergente'})`,
    );
  } else if (favoraveis === 0) {
    motivos.push('falta segunda evidência independente');
  }
  if (contrarias > 0) motivos.push(`${contrarias} divergência(s) independente(s)`);
  if (!numeroExato) motivos.push('número apenas equivalente');

  return `Correspondência provável: ${motivos.join('; ')}.`;
}

/** Remove duplicatas exatas, preservando todos os IDs equivalentes. */
function deduplicarDocumentos(
  documentos: readonly DocumentoCandidato[],
): { readonly documento: DocumentoCandidato; readonly equivalentes: readonly string[] }[] {
  const grupos = new Map<string, { documento: DocumentoCandidato; ids: string[] }>();

  for (const documento of documentos) {
    const chave = assinaturaDocumento(documento);
    const grupo = grupos.get(chave);
    if (grupo === undefined) {
      grupos.set(chave, { documento, ids: [documento.id] });
    } else {
      grupo.ids.push(documento.id);
    }
  }

  return [...grupos.values()].map(({ documento, ids }) => ({
    documento,
    equivalentes: ids.filter((id) => id !== documento.id),
  }));
}

/** Assinatura determinística para detectar documentos duplicados. */
function assinaturaDocumento(documento: DocumentoCandidato): string {
  return [
    documento.tipo,
    documento.numero.trim(),
    documento.serie ?? '',
    documento.exercicio ?? '',
    normalizarFornecedor(documento.fornecedor) ?? '',
    typeof documento.valor === 'number' ? documento.valor.toFixed(2) : '',
    documento.dataEmissao ?? '',
  ].join('|');
}

/** Normaliza fornecedor reutilizando a função única do leitor de extrato. */
function normalizarFornecedor(valor: string | undefined): string | undefined {
  if (valor === undefined) return undefined;
  const normalizado = normalizarTexto(valor).replace(/\s+/g, ' ').trim();
  return normalizado === '' ? undefined : normalizado;
}

/** Verifica contenção textual com comprimento mínimo (evita ruído). */
function contemTexto(a: string, b: string): boolean {
  const menor = a.length <= b.length ? a : b;
  if (menor.length < MIN_FORNECEDOR) return false;
  return a.includes(b) || b.includes(a);
}

/** Dígitos sem zeros à esquerda (para equivalência numérica determinística). */
function digitosNormalizados(numero: string): string {
  const digitos = numero.replace(/\D/g, '');
  if (digitos === '') return '';
  const semZeros = digitos.replace(/^0+/, '');
  return semZeros === '' ? '0' : semZeros;
}

/** Quantidade de dígitos significativos do número. */
function digitosSignificativos(numero: string): number {
  const normalizado = digitosNormalizados(numero);
  return normalizado === '' ? 0 : normalizado.length;
}

/** Parte uma data ISO `AAAA-MM-DD`; formatos desconhecidos são ignorados. */
function partesData(
  valor: string | undefined,
): { readonly ano: number; readonly mes: number; readonly dia: number } | null {
  if (valor === undefined) return null;
  const achado = /^(\d{4})-(\d{2})-(\d{2})$/.exec(valor.trim());
  if (achado === null) return null;
  const ano = Number(achado[1]);
  const mes = Number(achado[2]);
  const dia = Number(achado[3]);
  if (mes < 1 || mes > 12 || dia < 1 || dia > 31) return null;
  return { ano, mes, dia };
}

/** Formata valor com duas casas, sem depender de locale. */
function formatarValor(valor: number): string {
  return valor.toFixed(2);
}

/** Remove campos repetidos preservando a ordem. */
function campoUnicos(campos: readonly CampoEvidencia[]): CampoEvidencia[] {
  return [...new Set(campos)];
}

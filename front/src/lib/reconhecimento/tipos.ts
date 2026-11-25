/**
 * Tipos do motor de reconhecimento documental (P2.1 — E5.7).
 *
 * Somente TIPOS e normalizacao nesta etapa. O motor de estados, extracao e
 * correspondencia serao implementados em fases posteriores (P2.2+).
 *
 * Convencoes:
 *  - Portuguese sem acento nos identificadores, conforme AGENTS.md.
 *  - Nenhum tipo excessivamente generico; `any` proibido.
 *  - O texto original NUNCA e substituido pela forma normalizada.
 */

/** Tipos documentais reconheciveis nos historicos (E5.6.1). */
export type TipoDocumental =
  | 'NF'
  /** NFS-e — Nota Fiscal de Servicos Eletronica. */
  | 'NFSE'
  /** NF-e — Nota Fiscal Eletronica (categoria distinta de NFS-e). */
  | 'NFE'
  | 'RECIBO'
  | 'BOLETO'
  | 'CONTRATO'
  | 'ORDEM_SERVICO'
  | 'DOC_GENERICO'
  | 'INDETERMINADO';

/** Os oito estados de reconhecimento (E5.6.1) — definidos como tipo, nao implementados. */
export type EstadoReconhecimento =
  | 'REFERENCIA_IDENTIFICADA'
  | 'DOCUMENTO_ENCONTRADO'
  | 'CORRESPONDENCIA_PROVAVEL'
  | 'MULTIPLOS_CANDIDATOS'
  | 'DOCUMENTO_NAO_ENCONTRADO'
  | 'REFERENCIA_AMBIGUA'
  | 'REFERENCIA_INVALIDA_INSUFICIENTE'
  | 'AGUARDANDO_CONFIRMACAO_HUMANA';

/** Situacao de entrada invalida — motivos controlados (nao texto livre). */
export type MotivoInvalido =
  | 'ENTRADA_VAZIA'
  | 'PREFIXO_SEM_NUMERO'
  | 'NUMERO_NAO_NUMERICO'
  | 'EXERCICIO_INVALIDO'
  | 'TIPO_NAO_RECONHECIDO'
  | 'SEQUENCIA_ISOLADA';

/** Referencia documental original, extraida do historico (texto preservado). */
export interface ReferenciaDocumentalOriginal {
  /** Trecho EXATO como aparece no historico. Nunca alterado. */
  readonly textoOriginal: string;
  /** Posicao (indice) do trecho dentro do histórico. */
  readonly posicaoHistorico: number;
  /** Tipo detectado pelo prefixo (pode ser INDETERMINADO). */
  readonly tipoDetectado: TipoDocumental;
  /** Numero bruto como aparece (pode preservar zeros a esquerda). */
  readonly numeroBruto: string;
  /** Serie, quando presente no texto. */
  readonly serieBruta?: string;
  /** Exercicio bruto (ex.: "25" em "/25"). */
  readonly exercicioBruto?: string;
}

/** Referencia normalizada — chave estavel, sem perder o original. */
export interface ReferenciaNormalizada {
  /** Tipo normalizado. */
  readonly tipo: TipoDocumental;
  /** Numero normalizado (zeros a esquerda PRESERVADOS). */
  readonly numero: string;
  /** Serie normalizada, quando houver. */
  readonly serie?: string;
  /** Exercicio em 4 digitos (2025), quando houver. */
  readonly exercicio?: number;
  /** Chave estavel para comparacao e idempotencia. */
  readonly chave: string;
}

/** Campos comparaveis entre referencia/contexto e documento candidato. */
export type CampoEvidencia =
  | 'numero'
  | 'tipo'
  | 'fornecedor'
  | 'valor'
  | 'data'
  | 'serie'
  | 'exercicio';

/** Direcao de uma evidencia na comparacao. */
export type DirecaoEvidencia = 'FAVORAVEL' | 'CONTRARIA' | 'AUSENTE' | 'INFORMATIVA';

/** Dados contextuais disponiveis no historico do lancamento. */
export interface DadosContextoReferencia {
  readonly fornecedor?: string;
  readonly valor?: number;
  readonly data?: string;
  readonly codigoConta?: string;
}

/** Evidencia utilizada em uma correspondencia (origem rastreavel). */
export interface EvidenciaCorrespondencia {
  readonly campo: CampoEvidencia;
  readonly origem: 'historico' | 'documento' | 'regra';
  readonly confianca: 'ALTA' | 'MEDIA' | 'BAIXA';
  /** Direcao da evidencia na comparacao. */
  readonly direcao: DirecaoEvidencia;
  /** Explicacao legivel para auditoria. */
  readonly detalhe: string;
  /** Valor observado na referencia/contexto (texto, para rastreabilidade). */
  readonly valorReferencia?: string;
  /** Valor observado no documento candidato (texto, para rastreabilidade). */
  readonly valorDocumento?: string;
  /**
   * Conta como evidencia independente para a correspondencia exata?
   * Numero e tipo sao a condicao base, nao a segunda evidencia.
   */
  readonly independente: boolean;
}

/** Resultado da normalizacao de uma referencia. */
export type ResultadoNormalizacao =
  | {
      readonly sucesso: true;
      readonly original: ReferenciaDocumentalOriginal;
      readonly normalizada: ReferenciaNormalizada;
    }
  | {
      readonly sucesso: false;
      readonly original: ReferenciaDocumentalOriginal;
      readonly motivo: MotivoInvalido;
      readonly detalhe: string;
    };

/** Erro de entrada da normalizacao (para texto vazio ou sequencia isolada). */
export interface ErroNormalizacao {
  readonly motivo: MotivoInvalido;
  readonly detalhe: string;
  readonly textoRecebido: string;
}

/** Referencia documental extraida de um historico (P2.2). */
export interface ReferenciaExtraida {
  /** Tipo documental identificado pelo prefixo. */
  readonly tipo: TipoDocumental;
  /** Trecho EXATO do historico (nunca alterado). */
  readonly textoOriginal: string;
  /** Indice inicial da ocorrencia no historico (inclusivo). */
  readonly posicaoInicial: number;
  /** Indice final da ocorrencia no historico (exclusivo). */
  readonly posicaoFinal: number;
  /** Representacao normalizada (P2.1). */
  readonly normalizada: ReferenciaNormalizada;
}

/** Motivo pelo qual um candidato numerico NAO foi tratado como referencia. */
export type MotivoDescarte =
  | 'SEM_PREFIXO_DOCUMENTAL'
  | 'DATA'
  | 'VALOR_MONETARIO'
  | 'PARCELA'
  | 'CODIGO_FINANCEIRO'
  | 'PREFIXO_SEM_NUMERO'
  | 'NUMERO_INVALIDO';

/** Candidato numerico descartado (rastreabilidade — nao e referencia). */
export interface CandidatoDescartado {
  readonly textoOriginal: string;
  readonly posicaoInicial: number;
  readonly posicaoFinal: number;
  readonly motivo: MotivoDescarte;
}

/** Resultado completo da extracao de um historico. */
export interface ResultadoExtracao {
  /** Copia do historico recebido — nunca modificado. */
  readonly historicoOriginal: string;
  /** Referencias identificadas, em ordem de aparicao. */
  readonly referencias: readonly ReferenciaExtraida[];
  /** Numeros descartados (datas, valores, parcelas, codigos, sem prefixo). */
  readonly descartados: readonly CandidatoDescartado[];
}

// ---------------------------------------------------------------------------
// P2.3 — correspondencia documental (sem persistencia, sem vinculo)
// ---------------------------------------------------------------------------

/**
 * Documento candidato disponibilizado ao motor pelo chamador.
 *
 * FIXTURE/ENTRADA EM MEMORIA: o motor NAO consulta banco, Storage ou rede.
 * Apenas compara o que recebe.
 */
export interface DocumentoCandidato {
  /** Identificador do documento no conjunto fornecido (nao e FK de banco). */
  readonly id: string;
  readonly tipo: TipoDocumental;
  /** Numero documental como o documento declara. */
  readonly numero: string;
  readonly serie?: string;
  readonly exercicio?: number;
  readonly fornecedor?: string;
  readonly valor?: number;
  /** Data de emissao em ISO `AAAA-MM-DD`. Outros formatos sao ignorados. */
  readonly dataEmissao?: string;
  readonly descricao?: string;
}

/** Contexto do lancamento usado como evidencia (nunca inventado). */
export interface ContextoCorrespondencia {
  readonly fornecedor?: string;
  readonly valor?: number;
  /** Data do lancamento em ISO `AAAA-MM-DD`. */
  readonly dataLancamento?: string;
  /**
   * Historico original. Quando fornecido, o nome do fornecedor do documento
   * pode ser confirmado por presenca no texto (evidencia adicional).
   */
  readonly historicoOriginal?: string;
}

/** Divergencia explicitamente registrada entre referencia/contexto e documento. */
export interface Divergencia {
  readonly documentoId: string;
  readonly campo: CampoEvidencia;
  readonly valorReferencia: string;
  readonly valorDocumento: string;
  readonly detalhe: string;
}

/** Estados ANALITICOS da correspondencia (sem o estado de revisao humana). */
export type EstadoAnalise =
  | 'REFERENCIA_IDENTIFICADA'
  | 'DOCUMENTO_ENCONTRADO'
  | 'CORRESPONDENCIA_PROVAVEL'
  | 'MULTIPLOS_CANDIDATOS'
  | 'DOCUMENTO_NAO_ENCONTRADO'
  | 'REFERENCIA_AMBIGUA'
  | 'REFERENCIA_INVALIDA_INSUFICIENTE';

/** Compatibilidade tecnica de um candidato (nao e probabilidade). */
export type CompatibilidadeCandidato = 'EXATA' | 'PROVAVEL' | 'INCOMPATIVEL';

/** Avaliacao de um documento candidato contra uma referencia. */
export interface AvaliacaoCandidato {
  readonly documento: DocumentoCandidato;
  /** IDs de documentos equivalentes (duplicatas) agrupados neste candidato. */
  readonly documentosEquivalentes: readonly string[];
  readonly numeroExato: boolean;
  readonly tipoCompativel: boolean;
  readonly evidencias: readonly EvidenciaCorrespondencia[];
  readonly divergencias: readonly Divergencia[];
  readonly camposAusentes: readonly CampoEvidencia[];
  /** Quantidade de evidencias independentes favoraveis (fornecedor/valor/data). */
  readonly evidenciasIndependentes: number;
  readonly compatibilidade: CompatibilidadeCandidato;
  readonly justificativa: string;
}

/** Analise completa de uma referencia extraida. */
export interface AnaliseReferencia {
  /** Referencia original, preservada integralmente. */
  readonly referencia: ReferenciaExtraida;
  /** Situacao final apresentada (inclui AGUARDANDO_CONFIRMACAO_HUMANA). */
  readonly estado: EstadoReconhecimento;
  /** Classificacao tecnica da analise (sem o estado de revisao). */
  readonly estadoAnalise: EstadoAnalise;
  /** Candidatos avaliados (numero exato ou numericamente equivalente). */
  readonly candidatos: readonly AvaliacaoCandidato[];
  /** Evidencias da propria referencia (numero/tipo). */
  readonly evidencias: readonly EvidenciaCorrespondencia[];
  /** Divergencias de todos os candidatos, com o ID do documento. */
  readonly divergencias: readonly Divergencia[];
  /** Coincidencias isoladas (valor/fornecedor) sem numero compatível. */
  readonly indicativosIsolados: readonly EvidenciaCorrespondencia[];
  readonly camposAusentes: readonly CampoEvidencia[];
  readonly justificativa: string;
  readonly exigeRevisaoHumana: boolean;
  /** SEMPRE false: vinculo documental e ato humano, nunca automatico. */
  readonly vinculoConfirmado: false;
}

/** Resultado da correspondencia para um conjunto de referencias. */
export interface ResultadoCorrespondencia {
  readonly analises: readonly AnaliseReferencia[];
  readonly totalReferencias: number;
  readonly exigemRevisaoHumana: number;
  /** SEMPRE false: este motor nunca confirma vinculo. */
  readonly vinculoConfirmado: false;
}

/** Entrada do orquestrador: historico + documentos + contexto. */
export interface ResultadoReconhecimento {
  readonly extracao: ResultadoExtracao;
  readonly correspondencia: ResultadoCorrespondencia;
}

/**
 * Tipos do extrator de camada textual de PDF (P2.5c — E5.14).
 *
 * Somente extração técnica. Nenhum dado é gravado, nenhum vínculo é criado e
 * nenhuma decisão humana é tomada aqui. Os estados abaixo são TÉCNICOS.
 */

/** Estado técnico de uma página processada. */
export type EstadoPaginaTexto =
  | 'CONCLUIDA'
  | 'SEM_CAMADA_TEXTO'
  | 'TEXTO_INSUFICIENTE'
  | 'PAGINA_EM_BRANCO'
  | 'FALHA'
  | 'CANCELADO';

/** Estado técnico global do documento. */
export type EstadoExtracaoPdf =
  | 'CONCLUIDA'
  | 'PARCIAL'
  | 'SEM_CAMADA_TEXTO'
  | 'TEXTO_INSUFICIENTE'
  | 'INVALIDO'
  | 'PROTEGIDO'
  | 'FALHA'
  | 'CANCELADO';

/** Uma página extraída, com numeração original preservada (base 1). */
export interface PaginaTextoExtraida {
  /** Número original da página no PDF (1..N). Nunca reordenado. */
  readonly pagina: number;
  /** Texto da camada textual. String vazia quando não há texto. */
  readonly texto: string;
  /** Estado técnico da página. */
  readonly estado: EstadoPaginaTexto;
  /** A página contém operações de pintura (imagem/vetor)? */
  readonly temConteudoGrafico: boolean;
  /** A página pode precisar de OCR na P2.5d? Nunca é decisão humana. */
  readonly precisaOcr: boolean;
  /** Metadados técnicos da página. */
  readonly metadados: MetadadosPaginaTexto;
  /** Mensagem técnica quando há falha específica da página. */
  readonly mensagemErro?: string;
}

export interface MetadadosPaginaTexto {
  readonly tamanhoTexto: number;
  readonly operacoesGraficas: number;
  readonly operacoesTexto: number;
  /** true quando o texto foi limitado por segurança (página muito longa). */
  readonly textoTruncado: boolean;
}

/** Progresso reportado ao chamador, uma vez por página. */
export interface ProgressoExtracaoPdf {
  readonly pagina: number;
  readonly totalPaginas: number;
  readonly estado: EstadoPaginaTexto;
}

/** Entrada aceita pelo extrator — bytes em memória, nunca um caminho. */
export type FontePdf = Blob | ArrayBuffer | Uint8Array;

/** Limites e callbacks da extração. */
export interface OpcoesExtracaoPdf {
  /** Permite cancelar entre páginas e durante a leitura inicial. */
  readonly sinalAbort?: AbortSignal;
  /** Chamado após cada página (mesmo quando a página falha). */
  readonly aoProgresso?: (progresso: ProgressoExtracaoPdf) => void;
  /** Padrão: 200 páginas. */
  readonly limitePaginas?: number;
  /** Padrão: 20 MB (mesmo limite do bucket `documentos`). */
  readonly tamanhoMaximoBytes?: number;
  /** Padrão: 20 caracteres. Abaixo disso é TEXTO_INSUFICIENTE. */
  readonly minimoCaracteres?: number;
  /** Padrão: 200.000 caracteres por página. */
  readonly limiteCaracteresPorPagina?: number;
}

/**
 * Formato de cada linha a persistir em `public.documento_extracao`.
 * NÃO contém condomínio, documento, usuário nem chave de execução — esses
 * valores serão resolvidos pela RPC da P2.5e no backend.
 */
export interface RegistroExtracaoParaPersistencia {
  readonly pagina: number | null;
  readonly tipo_processamento: 'texto';
  readonly metodo: 'camada_texto_pdfjs';
  readonly versao_extrator: string;
  readonly resultado: 'SUCESSO' | 'FALHA';
  readonly estado: 'CONCLUIDA' | 'PARCIAL' | 'FALHA' | 'ILEGIVEL';
  readonly texto_extraido: string;
  readonly metadados_extraidos: Record<string, unknown>;
  readonly mensagem_erro?: string;
}

/** Resultado completo da extração. NÃO contém condomínio, usuário nem vínculo. */
export interface ResultadoExtracaoPdf {
  readonly paginas: readonly PaginaTextoExtraida[];
  readonly estado: EstadoExtracaoPdf;
  readonly totalPaginas: number;
  readonly paginasProcessadas: number;
  /** Páginas que podem precisar de OCR na P2.5d. */
  readonly paginasQuePrecisamOcr: readonly number[];
  /** Método e versão registrados para auditoria técnica. */
  readonly metodo: 'camada_texto_pdfjs';
  readonly versaoExtrator: string;
  readonly executadoEm: string;
  readonly mensagemErro?: string;
}

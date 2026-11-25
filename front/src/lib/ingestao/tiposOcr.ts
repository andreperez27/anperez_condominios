/** Tipos do OCR local sob demanda (P2.5d — E5.15). Técnico, nunca humano. */

export type EstadoPaginaOcr =
  | 'CONCLUIDA'
  | 'SEM_TEXTO'
  | 'TEXTO_INSUFICIENTE'
  | 'FALHA'
  | 'CANCELADO';

export type EstadoOcr =
  | 'CONCLUIDA'
  | 'PARCIAL'
  | 'SEM_TEXTO'
  | 'FALHA'
  | 'CANCELADO';

/** Imagem de uma página já renderizada pelo chamador (PDF permanece intacto). */
export interface ImagemPagina {
  readonly pagina: number;
  readonly imagem: Blob | ArrayBuffer | Uint8Array;
  readonly mimeType?: string;
}

export interface OpcoesOcr {
  readonly sinalAbort?: AbortSignal;
  readonly aoProgresso?: (progresso: ProgressoOcr) => void;
  readonly minimoCaracteres?: number;
  /** Caminhos locais — sobrescritos apenas em testes. Nada é buscado na rede. */
  readonly langPath?: string;
  readonly corePath?: string;
  readonly workerPath?: string;
  readonly cachePath?: string;
}

export interface ProgressoOcr {
  readonly pagina: number;
  readonly totalPaginas: number;
  readonly estado: EstadoPaginaOcr;
}

export interface PaginaOcrResultado {
  readonly pagina: number;
  readonly texto: string;
  readonly estado: EstadoPaginaOcr;
  readonly confiancaMediana: number | null;
  readonly mensagemErro?: string;
}

export interface ResultadoOcr {
  readonly paginas: readonly PaginaOcrResultado[];
  readonly estado: EstadoOcr;
  readonly totalPaginasSelecionadas: number;
  readonly paginasProcessadas: number;
  readonly metodo: 'ocr_local_tesseract';
  readonly idioma: 'por';
  readonly versaoExtrator: string;
  readonly executadoEm: string;
  readonly mensagemErro?: string;
}

/** Linha compatível com `documento_extracao`, sem tenant e sem decisão humana. */
export interface RegistroOcrParaPersistencia {
  readonly pagina: number;
  readonly tipo_processamento: 'ocr';
  readonly metodo: 'ocr_local_tesseract';
  readonly versao_extrator: string;
  readonly resultado: 'SUCESSO' | 'FALHA';
  readonly estado: 'CONCLUIDA' | 'PARCIAL' | 'ILEGIVEL' | 'FALHA';
  readonly texto_extraido: string;
  readonly metadados_extraidos: Record<string, unknown>;
  readonly mensagem_erro?: string;
}

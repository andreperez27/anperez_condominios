// @vitest-environment node
/**
 * Testes do motor de correspondencia documental (P2.3 — E5.9).
 *
 * TODOS os documentos usados aqui sao FIXTURES FICTICIOS criados para teste.
 * Nenhum documento real, nenhum vinculo, nenhuma consulta a banco/Storage.
 */
import { describe, expect, it } from 'vitest';
import {
  corresponderReferencias,
  extrairReferencias,
  reconhecerDocumentos,
} from '../src/lib/reconhecimento/index';
import type {
  DocumentoCandidato,
  EstadoReconhecimento,
  TipoDocumental,
} from '../src/lib/reconhecimento/index';

const FORNECEDOR_ALFA = 'FORNECEDOR FICTICIO ALFA LTDA';
const FORNECEDOR_BETA = 'FORNECEDOR FICTICIO BETA LTDA';

const CONTEXTO_ALFA = {
  fornecedor: FORNECEDOR_ALFA,
  valor: 100,
  dataLancamento: '2026-09-15',
};

/** Cria um documento FICTICIO de teste. Use `null` para omitir um metadado. */
function doc(entrada: {
  id: string;
  numero: string;
  tipo?: TipoDocumental;
  fornecedor?: string | null;
  valor?: number | null;
  dataEmissao?: string | null;
  serie?: string;
  exercicio?: number;
  descricao?: string;
}): DocumentoCandidato {
  return {
    id: entrada.id,
    numero: entrada.numero,
    tipo: entrada.tipo ?? 'NF',
    ...(entrada.serie !== undefined ? { serie: entrada.serie } : {}),
    ...(entrada.exercicio !== undefined ? { exercicio: entrada.exercicio } : {}),
    ...(entrada.fornecedor !== null
      ? { fornecedor: entrada.fornecedor ?? FORNECEDOR_ALFA }
      : {}),
    ...(entrada.valor !== null ? { valor: entrada.valor ?? 100 } : {}),
    ...(entrada.dataEmissao !== null
      ? { dataEmissao: entrada.dataEmissao ?? '2026-09-15' }
      : {}),
    ...(entrada.descricao !== undefined ? { descricao: entrada.descricao } : {}),
  };
}

function unica(
  historico: string,
  documentos?: readonly DocumentoCandidato[],
  contexto: {
    fornecedor?: string;
    valor?: number;
    dataLancamento?: string;
  } = {},
) {
  const resultado = reconhecerDocumentos(historico, documentos, contexto);
  expect(resultado.correspondencia.analises).toHaveLength(1);
  return resultado.correspondencia.analises[0]!;
}

const ESTADOS_VALIDOS: readonly EstadoReconhecimento[] = [
  'REFERENCIA_IDENTIFICADA',
  'DOCUMENTO_ENCONTRADO',
  'CORRESPONDENCIA_PROVAVEL',
  'MULTIPLOS_CANDIDATOS',
  'DOCUMENTO_NAO_ENCONTRADO',
  'REFERENCIA_AMBIGUA',
  'REFERENCIA_INVALIDA_INSUFICIENTE',
  'AGUARDANDO_CONFIRMACAO_HUMANA',
];

describe('1-4. Número/tipo compatíveis e divergências', () => {
  it('número e tipo compatíveis com 2+ evidências → DOCUMENTO_ENCONTRADO', () => {
    const analise = unica('NF 1234', [doc({ id: 'd1', numero: '1234' })], CONTEXTO_ALFA);
    expect(analise.estadoAnalise).toBe('DOCUMENTO_ENCONTRADO');
    expect(analise.estado).toBe('DOCUMENTO_ENCONTRADO');
    expect(analise.exigeRevisaoHumana).toBe(false);
    expect(analise.vinculoConfirmado).toBe(false);
    expect(analise.candidatos[0]?.evidenciasIndependentes).toBeGreaterThanOrEqual(2);
  });

  it('número compatível com fornecedor divergente → PROVAVEL + divergência', () => {
    const analise = unica(
      'NF 1234',
      [doc({ id: 'd1', numero: '1234' })],
      { fornecedor: FORNECEDOR_BETA, valor: 100, dataLancamento: '2026-09-15' },
    );
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.estado).toBe('AGUARDANDO_CONFIRMACAO_HUMANA');
    expect(analise.divergencias.some((d) => d.campo === 'fornecedor')).toBe(true);
    expect(analise.vinculoConfirmado).toBe(false);
  });

  it('número compatível com valor divergente → PROVAVEL + divergência', () => {
    const analise = unica(
      'NF 1234',
      [doc({ id: 'd1', numero: '1234' })],
      { valor: 250, dataLancamento: '2026-09-15' },
    );
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.divergencias.some((d) => d.campo === 'valor')).toBe(true);
  });

  it('número compatível com data divergente → PROVAVEL + divergência', () => {
    const analise = unica(
      'NF 1234',
      [doc({ id: 'd1', numero: '1234' })],
      { valor: 100, dataLancamento: '2026-10-05' },
    );
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.divergencias.some((d) => d.campo === 'data')).toBe(true);
  });
});

describe('5-6. Tipos distintos e números repetidos', () => {
  it('NF-e não corresponde a documento NFS-e (tipos incompatíveis)', () => {
    const analise = unica(
      'NF-e 500',
      [doc({ id: 'd1', numero: '500', tipo: 'NFSE' })],
      CONTEXTO_ALFA,
    );
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
    expect(analise.candidatos[0]?.compatibilidade).toBe('INCOMPATIVEL');
    expect(analise.divergencias.some((d) => d.campo === 'tipo')).toBe(true);
  });

  it('números iguais em fornecedores diferentes permanecem distinguíveis', () => {
    const analise = unica(
      'NF 777',
      [
        doc({ id: 'd1', numero: '777', fornecedor: FORNECEDOR_ALFA }),
        doc({ id: 'd2', numero: '777', fornecedor: FORNECEDOR_BETA }),
      ],
      { fornecedor: FORNECEDOR_ALFA, valor: 100 },
    );
    expect(analise.estadoAnalise).toBe('MULTIPLOS_CANDIDATOS');
    const alfa = analise.candidatos.find((c) => c.documento.id === 'd1')!;
    const beta = analise.candidatos.find((c) => c.documento.id === 'd2')!;
    expect(
      alfa.evidencias.some((e) => e.campo === 'fornecedor' && e.direcao === 'FAVORAVEL'),
    ).toBe(true);
    expect(
      beta.evidencias.some((e) => e.campo === 'fornecedor' && e.direcao === 'CONTRARIA'),
    ).toBe(true);
  });
});

describe('7. Referência curta (NF 99)', () => {
  it('só número e fornecedor não bastam para referência curta', () => {
    const analise = unica(
      'NF 99',
      [doc({ id: 'd1', numero: '99' })],
      { fornecedor: FORNECEDOR_ALFA },
    );
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.estado).toBe('AGUARDANDO_CONFIRMACAO_HUMANA');
  });

  it('fornecedor e valor compatíveis confirmam correspondência curta', () => {
    const analise = unica('NF 99', [doc({ id: 'd1', numero: '99' })], CONTEXTO_ALFA);
    expect(analise.estadoAnalise).toBe('DOCUMENTO_ENCONTRADO');
  });

  it('só o número nunca confirma referência curta', () => {
    const analise = unica('NF 99', [doc({ id: 'd1', numero: '99' })], {});
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.candidatos[0]?.evidenciasIndependentes).toBe(0);
  });
});

describe('8-10. Múltiplos candidatos, nenhum candidato e ambiguidade', () => {
  it('dois ou mais candidatos → MULTIPLOS_CANDIDATOS', () => {
    const analise = unica(
      'NF 888',
      [
        doc({ id: 'd1', numero: '888', fornecedor: FORNECEDOR_ALFA }),
        doc({ id: 'd2', numero: '888', fornecedor: FORNECEDOR_BETA }),
      ],
      { fornecedor: FORNECEDOR_ALFA },
    );
    expect(analise.estadoAnalise).toBe('MULTIPLOS_CANDIDATOS');
    expect(analise.candidatos).toHaveLength(2);
  });

  it('conjunto vazio → DOCUMENTO_NAO_ENCONTRADO', () => {
    const analise = unica('NF 1234', [], CONTEXTO_ALFA);
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
    expect(analise.candidatos).toHaveLength(0);
  });

  it('documentos com outros números → DOCUMENTO_NAO_ENCONTRADO', () => {
    const analise = unica('NF 1234', [doc({ id: 'd1', numero: '4321' })], CONTEXTO_ALFA);
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
  });

  it('referência genérica com múltiplos tipos → REFERENCIA_AMBIGUA', () => {
    const analise = unica(
      'Doc: 1415',
      [
        doc({ id: 'd1', numero: '1415', tipo: 'NF' }),
        doc({ id: 'd2', numero: '1415', tipo: 'NFSE' }),
      ],
      CONTEXTO_ALFA,
    );
    expect(analise.estadoAnalise).toBe('REFERENCIA_AMBIGUA');
    expect(analise.estado).toBe('AGUARDANDO_CONFIRMACAO_HUMANA');
  });
});

describe('11-14. Evidências insuficientes e metadados incompletos', () => {
  it('número isolado sem evidências suficientes → PROVAVEL (nunca encontrado)', () => {
    const analise = unica('NF 4321', [doc({ id: 'd1', numero: '4321' })], {});
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.candidatos[0]?.evidenciasIndependentes).toBe(0);
    expect(analise.vinculoConfirmado).toBe(false);
  });

  it('valor coincidente sem número documental não confirma', () => {
    const analise = unica('NF 5555', [doc({ id: 'd1', numero: '9999' })], { valor: 100 });
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
    expect(
      analise.indicativosIsolados.some((e) => e.campo === 'valor'),
    ).toBe(true);
    expect(analise.vinculoConfirmado).toBe(false);
  });

  it('fornecedor coincidente sem número documental não confirma', () => {
    const historico = `${FORNECEDOR_ALFA} NF 5555`;
    const analise = unica(
      historico,
      [doc({ id: 'd1', numero: '9999', fornecedor: FORNECEDOR_ALFA })],
      {},
    );
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
    expect(
      analise.indicativosIsolados.some((e) => e.campo === 'fornecedor'),
    ).toBe(true);
  });

  it('metadados incompletos são registrados como ausentes, nunca inventados', () => {
    const analise = unica(
      'NF 1234',
      [
        doc({
          id: 'd1',
          numero: '1234',
          fornecedor: null,
          valor: null,
          dataEmissao: null,
        }),
      ],
      {},
    );
    expect(analise.camposAusentes).toEqual(
      expect.arrayContaining(['fornecedor', 'valor', 'data']),
    );
    for (const evidencia of analise.candidatos[0]?.evidencias ?? []) {
      if (evidencia.direcao === 'AUSENTE') {
        expect(evidencia.valorReferencia).toBeUndefined();
      }
    }
  });
});

describe('15-16. Tipo incompatível e documento duplicado', () => {
  it('tipo documental incompatível gera divergência explícita', () => {
    const analise = unica(
      'CONTRATO 2046',
      [doc({ id: 'd1', numero: '2046', tipo: 'NF' })],
      CONTEXTO_ALFA,
    );
    expect(analise.estadoAnalise).toBe('DOCUMENTO_NAO_ENCONTRADO');
    expect(analise.divergencias.some((d) => d.campo === 'tipo')).toBe(true);
  });

  it('documento duplicado não gera falsa ambiguidade', () => {
    const base = {
      numero: '1234',
      fornecedor: FORNECEDOR_ALFA,
      valor: 100,
      dataEmissao: '2026-09-15',
    };
    const analise = unica(
      'NF 1234',
      [doc({ id: 'd1', ...base }), doc({ id: 'd2', ...base })],
      CONTEXTO_ALFA,
    );
    expect(analise.estadoAnalise).toBe('DOCUMENTO_ENCONTRADO');
    expect(analise.candidatos).toHaveLength(1);
    expect(analise.candidatos[0]?.documentosEquivalentes).toContain('d2');
  });
});

describe('17-18. Várias referências e vários candidatos', () => {
  it('várias referências no mesmo lançamento são analisadas em ordem', () => {
    const analise = reconhecerDocumentos(
      'NF 1111 / NFS-e 2222',
      [
        doc({ id: 'd1', numero: '1111', tipo: 'NF' }),
        doc({ id: 'd2', numero: '2222', tipo: 'NFSE' }),
      ],
      CONTEXTO_ALFA,
    ).correspondencia.analises;

    expect(analise).toHaveLength(2);
    expect(analise[0]?.referencia.normalizada.tipo).toBe('NF');
    expect(analise[1]?.referencia.normalizada.tipo).toBe('NFSE');
    expect(analise.map((a) => a.estadoAnalise)).toEqual([
      'DOCUMENTO_ENCONTRADO',
      'DOCUMENTO_ENCONTRADO',
    ]);
  });

  it('uma referência com vários candidatos lista todos', () => {
    const analise = unica(
      'NF 3333',
      [
        doc({ id: 'd1', numero: '3333', fornecedor: FORNECEDOR_ALFA }),
        doc({ id: 'd2', numero: '3333', fornecedor: FORNECEDOR_BETA }),
        doc({ id: 'd3', numero: '3333', fornecedor: 'FORNECEDOR FICTICIO GAMA LTDA' }),
      ],
      {},
    );
    expect(analise.estadoAnalise).toBe('MULTIPLOS_CANDIDATOS');
    expect(analise.candidatos).toHaveLength(3);
  });
});

describe('19-22. Determinismo, preservação e não promoção', () => {
  it('duas execuções produzem resultado idêntico', () => {
    const historico = 'NF 1234 / Doc: 1415';
    const documentos = [
      doc({ id: 'd1', numero: '1234' }),
      doc({ id: 'd2', numero: '1415', tipo: 'NF' }),
    ];
    const a = JSON.stringify(reconhecerDocumentos(historico, documentos, CONTEXTO_ALFA));
    const b = JSON.stringify(reconhecerDocumentos(historico, documentos, CONTEXTO_ALFA));
    expect(a).toBe(b);
  });

  it('preserva a referência e o histórico original byte a byte', () => {
    const historico = '  FORNECEDOR FICTICIO ALFA LTDA  NF-1234/25  FINAL  ';
    const resultado = reconhecerDocumentos(
      historico,
      [doc({ id: 'd1', numero: '1234', exercicio: 2025 })],
      CONTEXTO_ALFA,
    );
    expect(resultado.extracao.historicoOriginal).toBe(historico);
    const analise = resultado.correspondencia.analises[0]!;
    expect(
      historico.slice(
        analise.referencia.posicaoInicial,
        analise.referencia.posicaoFinal,
      ),
    ).toBe(analise.referencia.textoOriginal);
    expect(analise.referencia.normalizada.numero).toBe('1234');
    expect(analise.referencia.normalizada.exercicio).toBe(2025);
  });

  it('nenhum estado promove vínculo automaticamente', () => {
    const resultado = reconhecerDocumentos(
      'NF 1234 / NFS-e 2222 / Doc: 1415',
      [
        doc({ id: 'd1', numero: '1234' }),
        doc({ id: 'd2', numero: '2222', tipo: 'NFSE' }),
      ],
      CONTEXTO_ALFA,
    );
    expect(resultado.correspondencia.vinculoConfirmado).toBe(false);
    for (const analise of resultado.correspondencia.analises) {
      expect(analise.vinculoConfirmado).toBe(false);
      expect(ESTADOS_VALIDOS).toContain(analise.estado);
    }
  });

  it('é compatível com a extração da P2.2 (referências reaproveitadas)', () => {
    const historico = 'NF 1234 / Doc: 1415';
    const extracao = extrairReferencias(historico);
    const documentos = [doc({ id: 'd1', numero: '1234' })];
    const direto = corresponderReferencias(extracao.referencias, documentos, CONTEXTO_ALFA);
    const orquestrado = reconhecerDocumentos(historico, documentos, CONTEXTO_ALFA);
    expect(JSON.stringify(direto)).toBe(
      JSON.stringify(orquestrado.correspondencia),
    );
    expect(extracao.referencias).toHaveLength(2);
    expect(orquestrado.correspondencia.totalReferencias).toBe(2);
  });
});

describe('23-25. Casos complementares', () => {
  it('sem conjunto de documentos apenas identifica a referência', () => {
    const analise = unica('NF 1234', undefined, {});
    expect(analise.estadoAnalise).toBe('REFERENCIA_IDENTIFICADA');
    expect(analise.candidatos).toHaveLength(0);
  });

  it('número com 1 dígito significativo é insuficiente', () => {
    const analise = unica('NF 9', [doc({ id: 'd1', numero: '9' })], CONTEXTO_ALFA);
    expect(analise.estadoAnalise).toBe('REFERENCIA_INVALIDA_INSUFICIENTE');
  });

  it('número equivalente com zeros à esquerda é PROVAVEL, nunca exato', () => {
    const analise = unica(
      'NF 244/25',
      [doc({ id: 'd1', numero: '00244', exercicio: 2025 })],
      { fornecedor: FORNECEDOR_ALFA, valor: 100 },
    );
    expect(analise.estadoAnalise).toBe('CORRESPONDENCIA_PROVAVEL');
    expect(analise.candidatos[0]?.numeroExato).toBe(false);
    expect(analise.candidatos[0]?.compatibilidade).toBe('PROVAVEL');
  });
});

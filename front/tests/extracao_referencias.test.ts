// @vitest-environment node
/**
 * Testes da extracao de referencias documentais (P2.2 — E5.8).
 *
 * Funcoes puras: sem Supabase, sem banco, sem vinculo. Historico original
 * sempre preservado; numeros isolados nunca viram referencia.
 */
import { describe, expect, it } from 'vitest';
import { extrairReferencias } from '../src/lib/reconhecimento/index';
import type { ResultadoExtracao } from '../src/lib/reconhecimento/index';

function refs(historico: string): ResultadoExtracao['referencias'] {
  return extrairReferencias(historico).referencias;
}

/** Todo trecho extraido deve ser exatamente o slice do historico. */
function conferirRastreabilidade(historico: string): void {
  const resultado = extrairReferencias(historico);
  expect(resultado.historicoOriginal).toBe(historico);
  for (const r of resultado.referencias) {
    expect(historico.slice(r.posicaoInicial, r.posicaoFinal)).toBe(r.textoOriginal);
    expect(r.posicaoInicial).toBeGreaterThanOrEqual(0);
    expect(r.posicaoFinal).toBeGreaterThan(r.posicaoInicial);
    expect(r.posicaoFinal).toBeLessThanOrEqual(historico.length);
  }
}

describe('NF — diferentes formatos', () => {
  it('NF00244/25: sem espaco, com exercicio de 2 digitos', () => {
    const [r] = refs('NF00244/25');
    expect(r?.tipo).toBe('NF');
    expect(r?.normalizada.numero).toBe('00244');
    expect(r?.normalizada.exercicio).toBe(2025);
    expect(r?.textoOriginal).toBe('NF00244/25');
  });

  it('NF 00244/25 e NF-00244/25 produzem a mesma chave', () => {
    const a = refs('NF 00244/25')[0]!;
    const b = refs('NF-00244/25')[0]!;
    expect(a.normalizada.chave).toBe(b.normalizada.chave);
    expect(a.normalizada.numero).toBe('00244');
  });

  it('preserva zeros a esquerda no numero', () => {
    expect(refs('NF 000244/25')[0]?.normalizada.numero).toBe('000244');
  });

  it('NF 99: numero curto e extraido sem promocao a correspondencia', () => {
    const [r] = refs('NF 99');
    expect(r?.tipo).toBe('NF');
    expect(r?.normalizada.numero).toBe('99');
  });
});

describe('NFS-e (servicos) e NF-e (eletronica) — categorias distintas', () => {
  it('NFS-e 12345 e identificada como NFS-e', () => {
    const [r] = refs('NFS-e 12345');
    expect(r?.tipo).toBe('NFSE');
    expect(r?.normalizada.tipo).toBe('NFSE');
    expect(r?.normalizada.numero).toBe('12345');
  });

  it('NFSE 12345 e identificada como NFS-e', () => {
    const [r] = refs('NFSE 12345');
    expect(r?.tipo).toBe('NFSE');
    expect(r?.normalizada.numero).toBe('12345');
  });

  it('NF-e 12345 e identificada como NF-e (nao NFS-e)', () => {
    const [r] = refs('NF-E 12345');
    expect(r?.tipo).toBe('NFE');
    expect(r?.normalizada.tipo).toBe('NFE');
    expect(r?.normalizada.numero).toBe('12345');
  });

  it('NF-e e NFS-e produzem identificadores normalizados distintos', () => {
    const nfe = refs('NF-e 12345')[0]!;
    const nfse = refs('NFS-e 12345')[0]!;
    expect(nfe.normalizada.chave).toBe('NFE|N12345');
    expect(nfse.normalizada.chave).toBe('NFSE|N12345');
    expect(nfe.normalizada.chave).not.toBe(nfse.normalizada.chave);
    expect(nfe.tipo).not.toBe(nfse.tipo);
  });

  it('variacoes de espacos e hifens nao confundem as categorias', () => {
    for (const variacao of ['NF-e 12345', 'NFE 12345', 'NF E 12345', 'NF - E 12345']) {
      const resultado = extrairReferencias(variacao);
      expect(resultado.referencias).toHaveLength(1);
      expect(resultado.referencias[0]?.tipo).toBe('NFE');
      expect(resultado.referencias[0]?.normalizada.chave).toBe('NFE|N12345');
    }
    for (const variacao of ['NFS-e 12345', 'NFSE 12345', 'NFS E 12345', 'NFS - E 12345']) {
      const resultado = extrairReferencias(variacao);
      expect(resultado.referencias).toHaveLength(1);
      expect(resultado.referencias[0]?.tipo).toBe('NFSE');
      expect(resultado.referencias[0]?.normalizada.chave).toBe('NFSE|N12345');
    }
  });

  it('nenhuma referencia e convertida indevidamente para outra categoria', () => {
    expect(refs('NF-e 12345')[0]?.tipo).not.toBe('NFSE');
    expect(refs('NFS-e 12345')[0]?.tipo).not.toBe('NFE');
    expect(refs('NF-e 12345')[0]?.tipo).not.toBe('NF');
    expect(refs('NF 12345')[0]?.tipo).toBe('NF');
  });

  it('NF-e convive com NF, NFS-e e Doc no mesmo historico, na ordem correta', () => {
    const historico = 'NF 123 / NF-e 456 / NFS-e 789 / Doc: 1415';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias.map((r) => r.tipo)).toEqual([
      'NF',
      'NFE',
      'NFSE',
      'DOC_GENERICO',
    ]);
    expect(resultado.referencias.map((r) => r.normalizada.numero)).toEqual([
      '123',
      '456',
      '789',
      '1415',
    ]);
    conferirRastreabilidade(historico);
  });

  it('texto original de NF-e permanece intacto', () => {
    const historico = '  FORNECEDOR ABC  NF-E 12345  SERIE 1  ';
    const resultado = extrairReferencias(historico);
    expect(resultado.historicoOriginal).toBe(historico);
    const [r] = resultado.referencias;
    expect(r?.textoOriginal).toBe('NF-E 12345');
    expect(historico.slice(r!.posicaoInicial, r!.posicaoFinal)).toBe('NF-E 12345');
  });
});

describe('Recibos, contratos, OS e Doc', () => {
  it('REC 123 e RECIBO 987', () => {
    expect(refs('REC 123')[0]?.tipo).toBe('RECIBO');
    expect(refs('REC 123')[0]?.normalizada.numero).toBe('123');
    expect(refs('RECIBO 987')[0]?.tipo).toBe('RECIBO');
    expect(refs('RECIBO 987')[0]?.normalizada.numero).toBe('987');
  });

  it('CONTRATO 2046 e CONTRATO 01 ZELADOR', () => {
    expect(refs('CONTRATO 2046')[0]?.tipo).toBe('CONTRATO');
    expect(refs('CONTRATO 2046')[0]?.normalizada.numero).toBe('2046');
    expect(refs('CONTRATO 01 ZELADOR')[0]?.normalizada.numero).toBe('01');
  });

  it('OS 123 e ORDEM DE SERVICO 45', () => {
    expect(refs('OS 123')[0]?.tipo).toBe('ORDEM_SERVICO');
    expect(refs('OS 123')[0]?.normalizada.numero).toBe('123');
    expect(refs('ORDEM DE SERVICO 45')[0]?.normalizada.numero).toBe('45');
  });

  it('Doc: 1415 e Num. Doc: 1415', () => {
    expect(refs('Doc: 1415')[0]?.tipo).toBe('DOC_GENERICO');
    expect(refs('Doc: 1415')[0]?.normalizada.numero).toBe('1415');
    expect(refs('Num. Doc: 1415')[0]?.tipo).toBe('DOC_GENERICO');
    expect(refs('Num. Doc: 1415')[0]?.normalizada.numero).toBe('1415');
  });
});

describe('Boletos herdados do leitorExtrato', () => {
  it('RB.53708659 e CB.12345', () => {
    expect(refs('RB.53708659')[0]?.tipo).toBe('BOLETO');
    expect(refs('RB.53708659')[0]?.normalizada.numero).toBe('53708659');
    expect(refs('CB.12345')[0]?.tipo).toBe('BOLETO');
  });

  it('RB.123 (curto) nao vira boleto (exige 5 a 12 digitos)', () => {
    expect(refs('RB.123')).toHaveLength(0);
  });
});

describe('Multiplas referencias, repeticoes e posicoes', () => {
  it('extrai varias referencias e preserva a ordem', () => {
    const historico = 'PAG NF 123 E REC 456';
    const r = refs(historico);
    expect(r).toHaveLength(2);
    expect(r[0]?.tipo).toBe('NF');
    expect(r[1]?.tipo).toBe('RECIBO');
    expect(r[0]!.posicaoInicial).toBeLessThan(r[1]!.posicaoInicial);
    conferirRastreabilidade(historico);
  });

  it('referencias repetidas nao sao eliminadas', () => {
    const historico = 'NF 38580 / NF 38580';
    const r = refs(historico);
    expect(r).toHaveLength(2);
    expect(r[0]?.normalizada.chave).toBe(r[1]?.normalizada.chave);
    expect(r[0]!.posicaoInicial).not.toBe(r[1]!.posicaoInicial);
    conferirRastreabilidade(historico);
  });

  it('referencia no meio do historico: ISS NF 38580', () => {
    const historico = 'ISS NF 38580';
    const [r] = refs(historico);
    expect(r?.normalizada.numero).toBe('38580');
    expect(r?.posicaoInicial).toBe(historico.indexOf('NF 38580'));
    expect(r?.textoOriginal).toBe('NF 38580');
  });

  it('referencia no meio do historico: VEDRAGA NF 38580', () => {
    const historico = 'VEDRAGA NF 38580';
    const [r] = refs(historico);
    expect(r?.posicaoInicial).toBe(historico.indexOf('NF 38580'));
    expect(r?.textoOriginal).toBe('NF 38580');
  });
});

describe('Falsos positivos: datas, valores, parcelas e codigos', () => {
  it('datas e valores nao viram referencia', () => {
    const historico = 'PAGO EM 30/09/2026 NO VALOR DE R$ 1.234,56';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias).toHaveLength(0);
  });

  it('data e classificada como DATA nos descartados', () => {
    const resultado = extrairReferencias('PAGO EM 30/09/2026');
    expect(resultado.referencias).toHaveLength(0);
    expect(resultado.descartados.some((d) => d.textoOriginal === '2026' && d.motivo === 'DATA')).toBe(true);
  });

  it('parcela nao vira referencia nem documento', () => {
    const historico = 'Doc: 1415 - NADO AZUL PISCINAS LTDA - Parcela 1/13';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias).toHaveLength(1);
    expect(resultado.referencias[0]?.normalizada.numero).toBe('1415');
    expect(resultado.referencias.some((r) => r.normalizada.numero === '1' || r.normalizada.numero === '13')).toBe(false);
  });

  it('codigo financeiro (unidade) nao vira referencia', () => {
    const resultado = extrairReferencias('UNID. 000162');
    expect(resultado.referencias).toHaveLength(0);
    expect(resultado.descartados.some((d) => d.motivo === 'CODIGO_FINANCEIRO')).toBe(true);
  });

  it('numero isolado sem prefixo nao vira referencia', () => {
    const resultado = extrairReferencias('REFERENTE AO PROCESSO 123456');
    expect(resultado.referencias).toHaveLength(0);
    expect(resultado.descartados.some((d) => d.textoOriginal === '123456' && d.motivo === 'SEM_PREFIXO_DOCUMENTAL')).toBe(true);
  });

  it('historico sem referencia documental', () => {
    expect(refs('CONDOMINOS EM ATRASO - COBRANCA ADMINISTRATIVA')).toHaveLength(0);
  });
});

describe('Historicos reais do piloto 2025-05', () => {
  it('RC.ATR.UN.000133 RC.47535278 V.10/04/25 — nenhum falso positivo', () => {
    const historico = 'RC.ATR.UN.000133 RC.47535278 V.10/04/25';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias).toHaveLength(0);
    expect(resultado.historicoOriginal).toBe(historico);
  });

  it('VALOR REF.ISENCAO UNID. 000162 — codigo financeiro, nao documento', () => {
    const resultado = extrairReferencias('VALOR REF.ISENCAO UNID. 000162 - 05/2025');
    expect(resultado.referencias).toHaveLength(0);
    expect(resultado.descartados.some((d) => d.motivo === 'CODIGO_FINANCEIRO')).toBe(true);
  });

  it('NF 38788 com CONTRATO 01 ZELADOR — duas referencias, ordem preservada', () => {
    const historico =
      'VEDRAGA SERVICOS LTDA  NF 38788  PREST.SERVICOS REFERENTE A ABRIL/2025 CONFORME CONTRATO 01 ZELADOR';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias.map((r) => r.tipo)).toEqual(['NF', 'CONTRATO']);
    expect(resultado.referencias.map((r) => r.normalizada.numero)).toEqual(['38788', '01']);
    conferirRastreabilidade(historico);
  });

  it('Num. Doc composto preserva zeros a esquerda do primeiro bloco', () => {
    const historico =
      'Num. Doc: 00084979-14052025-00533384 - ENEL DISTRIBUICAO SAO PAULO - Contrato: 100184139348';
    const resultado = extrairReferencias(historico);
    expect(resultado.referencias[0]?.tipo).toBe('DOC_GENERICO');
    expect(resultado.referencias[0]?.normalizada.numero).toBe('00084979');
    expect(
      resultado.referencias.some((r) => r.tipo === 'CONTRATO' && r.normalizada.numero === '100184139348'),
    ).toBe(true);
    conferirRastreabilidade(historico);
  });

  it('NF 38580 e ISS NF 38580 produzem a mesma chave', () => {
    const a = extrairReferencias('NF 38580').referencias[0]!;
    const b = extrairReferencias('ISS NF 38580 VEDRAGA SERVICOS LTDA').referencias[0]!;
    expect(a.normalizada.chave).toBe(b.normalizada.chave);
  });
});

describe('Historico vazio, nulo e preservacao', () => {
  it('vazio e nulo devolvem resultado vazio', () => {
    for (const entrada of ['', null, undefined, '   ']) {
      const resultado = extrairReferencias(entrada as string | null | undefined);
      expect(resultado.referencias).toHaveLength(0);
      expect(resultado.descartados).toHaveLength(0);
    }
  });

  it('historicoOriginal preserva byte a byte o texto recebido', () => {
    const historico = '  ISS  NF-00244/25  FORNECEDOR ABC  ';
    const resultado = extrairReferencias(historico);
    expect(resultado.historicoOriginal).toBe(historico);
    conferirRastreabilidade(historico);
  });

  it('nenhuma ocorrencia e duplicada indevidamente', () => {
    expect(refs('NF 123')).toHaveLength(1);
    expect(refs('Doc: 1415')).toHaveLength(1);
  });

  it('determinismo: duas execucoes produzem o mesmo resultado', () => {
    const historico = 'PAG NF 123 / NFS-e 999 / Doc: 1415 - Parcela 1/13 / RB.53708659';
    const a = JSON.stringify(extrairReferencias(historico));
    const b = JSON.stringify(extrairReferencias(historico));
    expect(a).toBe(b);
  });
});

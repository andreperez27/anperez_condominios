// @vitest-environment node
/**
 * Testes da normalizacao documental (P2.1 — E5.7).
 *
 * Cobre: formatos NF/NFS-e, espacos/separadores, zeros a esquerda, numeros
 * curtos, referencias repetidas, entradas vazias/invalidas, preservacao do
 * texto original e idempotencia. NENHUM teste depende de Supabase.
 */
import { describe, expect, it } from 'vitest';
import { normalizarReferencia, contemReferencia } from '../src/lib/reconhecimento/index';
import type { ResultadoNormalizacao } from '../src/lib/reconhecimento/index';

function sucesso(resultado: ResultadoNormalizacao) {
  expect(resultado.sucesso).toBe(true);
  if (!resultado.sucesso) throw new Error('esperado sucesso');
  return resultado;
}

describe('normalizacao de referencias documentais', () => {
  it('NF00244/25 — referencia exata com exercicio de 2 digitos', () => {
    const r = sucesso(normalizarReferencia('NF00244/25', 10));
    expect(r.normalizada.tipo).toBe('NF');
    expect(r.normalizada.numero).toBe('00244');
    expect(r.normalizada.exercicio).toBe(2025);
    expect(r.normalizada.chave).toBe('NF|N00244|A2025');
    expect(r.original.textoOriginal).toBe('NF00244/25');
    expect(r.original.posicaoHistorico).toBe(10);
  });

  it('NF 00244/25 e NF-00244/25 produzem a mesma chave', () => {
    const a = sucesso(normalizarReferencia('NF 00244/25'));
    const b = sucesso(normalizarReferencia('NF-00244/25'));
    expect(a.normalizada.chave).toBe(b.normalizada.chave);
    expect(a.normalizada.numero).toBe('00244');
  });

  it('preserva zeros a esquerda', () => {
    const r = sucesso(normalizarReferencia('NF 000244/25'));
    expect(r.normalizada.numero).toBe('000244');
    expect(r.normalizada.numero).not.toBe('244');
  });

  it('NFS-e 12345 e NFS-e 12345 com hifen', () => {
    const r = sucesso(normalizarReferencia('NFS-e 12345'));
    expect(r.normalizada.tipo).toBe('NFSE');
    expect(r.normalizada.numero).toBe('12345');
  });

  it('NF-e e NFS-e sao categorias distintas na normalizacao', () => {
    const nfe = sucesso(normalizarReferencia('NF-e 12345'));
    const nfse = sucesso(normalizarReferencia('NFS-e 12345'));
    expect(nfe.normalizada.tipo).toBe('NFE');
    expect(nfse.normalizada.tipo).toBe('NFSE');
    expect(nfe.normalizada.chave).toBe('NFE|N12345');
    expect(nfse.normalizada.chave).toBe('NFSE|N12345');
    expect(nfe.normalizada.chave).not.toBe(nfse.normalizada.chave);
  });

  it('variacoes de espacos e hifens mantem NF-e como NF-e', () => {
    for (const texto of ['NF-e 12345', 'NFE 12345', 'NF E 12345', 'NF - E 12345']) {
      const r = sucesso(normalizarReferencia(texto));
      expect(r.normalizada.tipo).toBe('NFE');
      expect(r.normalizada.chave).toBe('NFE|N12345');
    }
  });

  it('Doc: 1415 e Num. Doc: 1415 sao DOC_GENERICO', () => {
    const a = sucesso(normalizarReferencia('Doc: 1415'));
    const b = sucesso(normalizarReferencia('Num. Doc: 1415'));
    expect(a.normalizada.tipo).toBe('DOC_GENERICO');
    expect(b.normalizada.tipo).toBe('DOC_GENERICO');
    expect(a.normalizada.numero).toBe('1415');
    expect(b.normalizada.numero).toBe('1415');
    expect(a.normalizada.chave).toBe(b.normalizada.chave);
  });

  it('RB.53708659 — boleto reutiliza prefixo conhecido', () => {
    const r = sucesso(normalizarReferencia('RB.53708659'));
    expect(r.normalizada.tipo).toBe('BOLETO');
    expect(r.normalizada.numero).toBe('53708659');
  });

  it('numero curto NF 99 e preservado (nao vira 99 com zeros removidos)', () => {
    const r = sucesso(normalizarReferencia('NF 99'));
    expect(r.normalizada.numero).toBe('99');
    expect(r.normalizada.exercicio).toBeUndefined();
    // Numeros curtos NAO sao automaticamente confirmados — a normalizacao
    // apenas extrai; a correspondencia (P2.3) exigira 2 evidencias.
  });

  it('referencia repetida no mesmo historico mantem posicoes distintas', () => {
    const historico = 'PAG NF 38580 / ESTorno NF 38580';
    const primeira = sucesso(normalizarReferencia('NF 38580', 5));
    const segunda = sucesso(normalizarReferencia('NF 38580', 25));
    expect(primeira.original.posicaoHistorico).toBe(5);
    expect(segunda.original.posicaoHistorico).toBe(25);
    // A chave normalizada e' a MESMA — a posicao e' que distingue as linhas.
    expect(primeira.normalizada.chave).toBe(segunda.normalizada.chave);
    expect(historico.length).toBeGreaterThan(0);
  });

  it('entrada vazia retorna motivo controlado', () => {
    for (const texto of ['', '   ', '\t']) {
      const r = normalizarReferencia(texto);
      expect(r.sucesso).toBe(false);
      if (!r.sucesso) expect(r.motivo).toBe('ENTRADA_VAZIA');
    }
  });

  it('numero isolado sem prefixo NAO e referencia', () => {
    for (const texto of ['123456', 'NF', 'NF /25', 'abc 123']) {
      const r = normalizarReferencia(texto);
      expect(r.sucesso).toBe(false);
      if (!r.sucesso) {
        expect(['TIPO_NAO_RECONHECIDO', 'PREFIXO_SEM_NUMERO', 'NUMERO_NAO_NUMERICO']).toContain(r.motivo);
      }
    }
  });

  it('exercicio invalido (3 digitos) e recusado', () => {
    // "/000" tem 3 digitos: nao casa com o padrao de 2 ou 4 digitos e cai
    // como parte do numero, resultando em numero nao numerico ou invalido.
    const r = normalizarReferencia('NF 244/000');
    expect(r.sucesso).toBe(false);
    if (!r.sucesso) {
      expect(['EXERCICIO_INVALIDO', 'NUMERO_NAO_NUMERICO']).toContain(r.motivo);
    }
  });

  it('preserva o texto original mesmo quando normalizado', () => {
    const original = '  ISS   NF-00244/25  FORNECEDOR  ';
    const resultado = normalizarReferencia(original, 7);
    if (!resultado.sucesso) {
      throw new Error(`motivo=${resultado.motivo} detalhe=${resultado.detalhe}`);
    }
    expect(resultado.original.textoOriginal).toBe(original);
  });

  it('idempotencia: normalizar duas vezes produz a mesma chave', () => {
    const r1 = sucesso(normalizarReferencia('NF 00244/25'));
    const r2 = sucesso(normalizarReferencia(r1.original.textoOriginal));
    expect(r2.normalizada.chave).toBe(r1.normalizada.chave);
  });

  it('contemReferencia detecta prefixo sem extrair', () => {
    expect(contemReferencia('PAGAMENTO NF00244/25 FORNECEDOR')).toBe(true);
    expect(contemReferencia('CONDOMINOS EM ATRASO 123')).toBe(false);
  });
});

import { useState } from 'react'
import Badge from './Badge.jsx'
import { moeda, numero } from '../../lib/formato.js'

/* ============================================================================
   CARTAO INDICADOR ANALITICO (E6.7.2-A)
   ----------------------------------------------------------------------------
   Apresenta UM indicador devolvido por fn_indicadores_competencia. Nao calcula
   nada: natureza, estado, valor, fonte e limitacoes vem do banco. Valor ausente
   e' exibido como "sem valor disponivel" — nunca como zero.
   ========================================================================== */

const NATUREZA = {
  declarada: { rotulo: 'declarado no documento', variante: 'info' },
  calculada: { rotulo: 'calculado pelo sistema', variante: 'provisorio' },
  verificada: { rotulo: 'verificado com evidencias', variante: 'sucesso' },
}

const ESTADO = {
  calculado: { rotulo: 'calculado', variante: 'provisorio' },
  complementado: { rotulo: 'complementado', variante: 'info' },
  conciliado: { rotulo: 'conciliado', variante: 'sucesso' },
  pendente_documentacao: { rotulo: 'aguardando documento', variante: 'neutro' },
  divergencia_esclarecer: { rotulo: 'divergencia a esclarecer', variante: 'alerta' },
}

function valorLegivel(indicador) {
  if (!indicador.disponivel) return 'sem valor disponivel'
  if (indicador.formato === 'moeda' && indicador.valor !== null) return moeda(indicador.valor)
  if (indicador.formato === 'numero' && indicador.valor !== null) return numero(indicador.valor)
  if (indicador.formato === 'lista') {
    const tamanho = Array.isArray(indicador.serie)
      ? indicador.serie.length
      : Array.isArray(indicador.detalhes)
        ? indicador.detalhes.length
        : Array.isArray(indicador.pendencias)
          ? indicador.pendencias.length
          : 0
    return `${tamanho} item(ns)`
  }
  return indicador.valor !== null ? String(indicador.valor) : 'sem valor disponivel'
}

export default function CartaoIndicadorAnalitico({ indicador }) {
  const [aberto, setAberto] = useState(false)
  const natureza = NATUREZA[indicador.natureza] || NATUREZA.calculada
  const estado = ESTADO[indicador.estado_analitico] || ESTADO.pendente_documentacao

  return (
    <article
      className="cartao-indicador"
      data-natureza={indicador.natureza}
      data-estado={indicador.estado_analitico}
    >
      <div className="cartao-indicador__cabecalho">
        <h4 className="cartao-indicador__titulo">{indicador.nome}</h4>
        <span className="cartao-indicador__etiquetas">
          <Badge variante={natureza.variante}>{natureza.rotulo}</Badge>
          <Badge variante={estado.variante}>{estado.rotulo}</Badge>
        </span>
      </div>

      <p className={`cartao-indicador__valor${indicador.disponivel ? '' : ' cartao-indicador__valor--ausente'}`}>
        {valorLegivel(indicador)}
      </p>
      <p className="cartao-indicador__descricao">{indicador.descricao_morador}</p>
      {indicador.limitacao ? (
        <p className="cartao-indicador__limitacao">{indicador.limitacao}</p>
      ) : null}

      <button
        type="button"
        className="cartao-indicador__detalhe-botao"
        aria-expanded={aberto}
        onClick={() => setAberto((v) => !v)}
      >
        {aberto ? 'Menos detalhes' : 'Mais detalhes'}
      </button>

      {aberto ? (
        <dl className="cartao-indicador__detalhes">
          <div>
            <dt>Competência</dt>
            <dd>
              {String(indicador.competencia_ano || '')}-
              {String(indicador.competencia_mes || '').padStart(2, '0')}
            </dd>
          </div>
          <div>
            <dt>Fonte</dt>
            <dd>{indicador.fonte_documental}</dd>
          </div>
          {indicador.documento_resolve ? (
            <div>
              <dt>Documento que pode esclarecer</dt>
              <dd>{indicador.documento_resolve}</dd>
            </div>
          ) : null}
          {indicador.atualizado_em ? (
            <div>
              <dt>Atualizado em</dt>
              <dd>{new Date(indicador.atualizado_em).toLocaleString('pt-BR')}</dd>
            </div>
          ) : null}
          {indicador.detalhes?.valor_total !== undefined ? (
            <div>
              <dt>Valor dos itens sem classificação</dt>
              <dd>{moeda(indicador.detalhes.valor_total)}</dd>
            </div>
          ) : null}
          {Array.isArray(indicador.pendencias) && indicador.pendencias.length ? (
            <div>
              <dt>Pendências relacionadas</dt>
              <dd>
                <ul>
                  {indicador.pendencias.map((p, i) => (
                    <li key={`${p.titulo || 'pendencia'}-${i}`}>
                      {p.titulo || p.descricao}
                      {p.impacto ? ` (${p.impacto})` : ''}
                    </li>
                  ))}
                </ul>
              </dd>
            </div>
          ) : null}
        </dl>
      ) : null}
    </article>
  )
}

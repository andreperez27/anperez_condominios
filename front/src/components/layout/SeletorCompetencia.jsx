import Seletor from '../ui/Seletor.jsx'
import { competenciaCurta } from '../../lib/formato.js'

/**
 * Seletor de COMPETENCIA (AAAA-MM). O valor e' o `uuid` da competencia — o
 * identificador que o banco usa —; o rotulo e' o periodo, para o usuario.
 */
export default function SeletorCompetencia({ competencias = [], ativo, aoMudar, rotulo = 'Competencia' }) {
  const opcoes = (competencias || [])
    .slice()
    .sort((a, b) => (a.ano === b.ano ? b.mes - a.mes : b.ano - a.ano))
    .map((c) => ({
      valor: c.id,
      rotulo: competenciaCurta(`${c.ano}-${String(c.mes).padStart(2, '0')}`),
    }))

  return (
    <Seletor
      rotulo={rotulo}
      valor={ativo}
      opcoes={opcoes}
      aoMudar={aoMudar}
      vazio={opcoes.length ? 'Selecione' : 'sem competencia'}
    />
  )
}

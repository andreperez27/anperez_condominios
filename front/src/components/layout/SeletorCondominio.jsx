import Seletor from '../ui/Seletor.jsx'

export default function SeletorCondominio({ condominios = [], ativo, aoMudar }) {
  const opcoes = condominios.map((c) => ({
    valor: c.id,
    rotulo: c.nome || c.id,
  }))
  return (
    <Seletor
      rotulo="Condominio"
      valor={ativo}
      opcoes={opcoes}
      aoMudar={aoMudar}
      vazio={opcoes.length ? 'Selecione' : 'sem condominio'}
    />
  )
}

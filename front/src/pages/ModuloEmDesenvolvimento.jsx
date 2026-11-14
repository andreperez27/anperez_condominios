import { useParams } from 'react-router-dom'
import Card from '../components/ui/Card.jsx'
import { MODULOS } from '../lib/rotas.js'

/* Modulo sem implementacao: a tela DIZ que nao existe (nao simula dados
   nem valores). */
export default function ModuloEmDesenvolvimento() {
  const { moduloId } = useParams()
  const modulo = MODULOS.find((m) => m.id === moduloId)

  return (
    <div className="painel">
      <header className="painel__cabecalho">
        <div>
          <h1>{modulo?.titulo || 'Modulo'}</h1>
          <p className="painel__subtitulo">Em desenvolvimento</p>
        </div>
      </header>
      <Card>
        <p className="vazio__texto">
          Este modulo ainda nao foi construido. Nada aqui e simulado: nao ha dados
          de exemplo nem valores ficticios.
        </p>
        <p className="vazio__texto vazio__texto--suave">
          O backend necessario (RPCs e superficies de leitura) esta no
          planejamento da Fase 1.3 e depende das proximas entregas.
        </p>
      </Card>
    </div>
  )
}

import { EstadoVazio } from './Estados.jsx'

/**
 * Tabela com cabecalho fixo, coluna numerica alinhada a direita e estado
 * vazio proprio. `colunas` = [{ chave, rotulo, numerica?, largura? }].
 */
export default function Tabela({ colunas, linhas, vazio = 'Nenhum registro para o periodo.', aoClicar, className = '' }) {
  if (!linhas || linhas.length === 0) {
    return <EstadoVazio titulo={vazio} />
  }
  return (
    <div className={`tabela__container ${className}`.trim()}>
      <table className="tabela">
        <thead>
          <tr>
            {colunas.map((c) => (
              <th key={c.chave} style={c.largura ? { width: c.largura } : undefined} className={c.numerica ? 'num' : undefined}>
                {c.rotulo}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {linhas.map((linha, i) => (
            <tr key={linha.id || i} onClick={aoClicar ? () => aoClicar(linha) : undefined}>
              {colunas.map((c) => (
                <td key={c.chave} className={c.numerica ? 'num' : undefined}>
                  {c.render ? c.render(linha) : (linha[c.chave] ?? '—')}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

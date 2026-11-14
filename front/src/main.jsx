import { StrictMode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter } from 'react-router-dom'
import App from './App.jsx'
import { SessaoContexto } from './context/SessaoContexto.jsx'
import { BASENAME } from './lib/rotas.js'
import './styles/global.css'

createRoot(document.getElementById('root')).render(
  <StrictMode>
    <BrowserRouter basename={BASENAME}>
      <SessaoContexto>
        <App />
      </SessaoContexto>
    </BrowserRouter>
  </StrictMode>,
)

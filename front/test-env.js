// Test script to verify Vite environment variables
// This is run with: node test-env.js

// Read .env files manually to verify
import fs from 'fs';
import path from 'path';

import fs from 'fs';
import path from 'path';

const frontDir = './';
const envFiles = [
  '.env.local',
  '.env.dev.local', 
  '.env.devremoto.local',
  '.env.devremoto.example'
];

console.log('=== Verificacao de arquivos .env ===');
let localExists = false;

for (const file of envFiles) {
  const filePath = path.join(frontDir, file);
  if (fs.existsSync(filePath)) {
    const content = fs.readFileSync(filePath, 'utf-8');
    const urlMatch = content.match(/VITE_SUPABASE_URL=[^\s]+/);
    const envMatch = content.match(/VITE_AMBIENTE=[^\s]+/);
    console.log(`\n${file}:`);
    console.log(`  VITE_SUPABASE_URL: ${urlMatch ? urlMatch[0].split('=')[1] : 'NAO ENCONTRADO'}`);
    console.log(`  VITE_AMBIENTE: ${envMatch ? envMatch[0].split('=')[1] : 'NAO ENCONTRADO'}`);
    if (file === '.env.local') localExists = true;
  } else {
    console.log(`\n${file}: NAO EXISTE`);
  }
}

console.log(`\n.env.local existe: ${localExists}`);

// Check what Vite would load - .env.local has highest priority
console.log('\n--- Analise de prioridade Vite ---');
console.log('.env.local tem prioridade mais alta que .env.devremoto.local');
if (!localExists) {
  console.log('.env.local removido -> Vite carregara .env.devremoto.local');
} else {
  console.log('.env.local presente -> ele sobrescrevera .env.devremoto.local');
}
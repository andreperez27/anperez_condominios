from pathlib import Path
import shutil
origem = Path(r'G:\Anperez_Condominios')
destino = Path(r'C:\Users\andre\AppData\Local\Temp\opencode\e653_dev\bat_originais')
destino.mkdir(parents=True, exist_ok=True)
for nome in ['iniciar-local.bat', 'usar-local.bat', 'usar-producao.bat']:
    p = origem / nome
    if p.exists():
        shutil.copy2(p, destino / nome)
        print('backup', nome, p.stat().st_size)
print('destino', destino)

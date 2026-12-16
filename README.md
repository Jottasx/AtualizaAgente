# Gerenciador de Atualização Fortes AC Agent (Multi-POD)

Conjunto de scripts PowerShell e utilitários Batch para mapeamento, atualização em massa e recuperação de falhas do **Agente Fortes AC** (`Agente.exe` e `AtualizaCL.exe`) em ambientes multi-servidor (PODs).

## Arquitetura e Performance

Para eliminar gargalos de latência SMB e bloqueios de antivírus/EDR na leitura de cabeçalhos PE pela rede, os scripts operam em **execução local** diretamente no disco físico de cada servidor:

* **Descoberta Dinâmica de Volume:** Consulta o compartilhamento `Share` via WMI (`Win32_Share`) para localizar automaticamente o caminho físico local (ex.: `D:\Share\sistemas`), independentemente da letra de unidade de cada POD.
* **Compatibilidade Universal:** Escrito com APIs .NET (`System.IO`) e WMI compatíveis desde o **Windows Server 2008 R2 (PowerShell 2.0)** até o **Windows Server 2022**.
* **Processamento Paralelo:** Utiliza `RunspacePool` (8 threads simultâneas) no mapeamento para acelerar o I/O de disco sem travar o console.
* **Replicação Centralizada:** O utilitário `robocopy` sincroniza scripts, binários e configurações a partir de qualquer POD para os demais servidores da infraestrutura.

---

## Estrutura de Arquivos

Salve todos os arquivos no diretório local `C:\AtualizaAgente\` de um servidor matriz:

```text
C:\AtualizaAgente\
├── Menu_AtualizaAgente.bat         # Painel interativo principal (ponto de entrada)
├── Replicar_AtualizaAgente.bat     # Sincroniza a pasta C:\AtualizaAgente para os outros PODs
├── 1_Mapear_Clientes.ps1           # Audita versões de AC, Agente, AtualizaCL e detecta bugs
├── 2_Atualizar_Agente.ps1          # Atualiza o Agente.exe em clientes com AC compatível
├── 3_Atualizar_AtualizaCL.ps1      # Recupera Agente$$$.$$$ e força troca do AtualizaCL.exe
├── config.txt                      # Parâmetros de filtro e versões compatíveis
├── Agente.exe                      # Binário de referência (ignorado no Git)
└── AtualizaCL.exe                  # Binário de referência (ignorado no Git)
```

---

## Configuração (`config.txt`)

Edite o arquivo `config.txt` antes de replicar para os demais servidores:

```ini
# Caminhos dos novos executaveis (em branco = busca automaticamente na propria pasta C:\AtualizaAgente)
ArquivoOrigemAgente=
ArquivoOrigemAtualizaCL=

# Filtro de clientes: aceita "TODOS", um unico nome ou varios separados por virgula
FiltroCliente=TODOS

# Versoes do AC.exe permitidas (separe por virgula, aceita curinga * ou "TODOS")
VersoesACCompativeis=8.30.4.*
```

---

## Como Usar

1. Coloque os arquivos novos de `Agente.exe` e `AtualizaCL.exe` dentro de `C:\AtualizaAgente\` no servidor onde você está conectado.
2. Execute o **`Menu_AtualizaAgente.bat`** como Administrador.
3. Utilize as opções do painel:
   * **`[1]` Mapear Clientes:** Gera o relatório `Mapeamento_Local_<SERVIDOR>_<DATA>.txt` com o diagnóstico completo e destaca pendências/bugs na tela.
   * **`[2]` Atualizar Agente.exe:** Substitui o `Agente.exe` apenas nos clientes cuja versão do `AC.exe` atenda ao filtro `VersoesACCompativeis`.
   * **`[3]` Corrigir Agente$$$ e AtualizaCL:** Renomeia arquivos travados `Agente$$$.$$$` de volta para `Agente.exe` e atualiza o `AtualizaCL.exe` (incluindo exceção automática para ACs incompatíveis caso o bug seja detectado).
   * **`[4]` Replicar pasta para os outros servidores:** Espelha o conteúdo de `C:\AtualizaAgente\` para todos os outros PODs da lista.

---

## Relatórios e Logs Gerados

Cada execução salva arquivos de auditoria locais na própria pasta `C:\AtualizaAgente\`:

* `Mapeamento_Local_<HOST>_<YYYYMMDD_HHMM>.txt`
* `Log_Agente_Sucesso_<HOST>_<YYYYMMDD_HHMM>.txt` / `Log_Agente_Falhas_...txt`
* `Log_AtualizaCL_Sucesso_<HOST>_<YYYYMMDD_HHMM>.txt` / `Log_AtualizaCL_Falhas_...txt`

*(Os binários `.exe` e os arquivos de log gerados são ignorados automaticamente pelo `.gitignore`).*

---

## Licença

Este projeto está licenciado sob a **Licença MIT** — consulte o arquivo `LICENSE` para mais detalhes.
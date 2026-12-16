# Automação de Atualização — Agente Fortes AC (Ambiente Nuvem)

Conjunto de scripts em **PowerShell** desenvolvido para auditar, atualizar e corrigir falhas de atualização dos executáveis `Agente.exe` e `AtualizaCL.exe` do sistema **Fortes AC** distribuídos em 9 servidores de arquivos em nuvem (POD1 a POD9).

---

## 📋 Visão Geral do Problema Resolvido

Em ambientes compartilhados com milhares de bases de clientes, a atualização manual dos executáveis torna-se inviável e suscetível a falhas quando:
1. O cliente está com o `Agente.exe` em execução (bloqueio de escrita pelo Windows).
2. Existem clientes em versões antigas do `AC.exe` que não devem receber executáveis incompatíveis.
3. O atualizador nativo (`AtualizaCL.exe`) falha durante a troca e deixa o executável quebrado como `Agente$$$.$$$`, impedindo a abertura do sistema.

Esta ferramenta automatiza todo o ciclo de diagnóstico, atualização seletiva e recuperação de arquivos corrompidos com geração completa de logs em `.txt`.

---

## 📁 Estrutura de Arquivos do Projeto

Todos os arquivos devem residir no mesmo diretório (ex: `C:\Users\tec.pedro\Desktop\AtualizaAgente\`):

```text
AtualizaAgente/
├── Agente.exe                   # Executável atualizado de referência
├── AtualizaCL.exe               # Atualizador atualizado de referência
├── config.txt                   # Arquivo central de parâmetros e filtros
├── 1_Mapear_Clientes.ps1        # Script 1: Auditoria e mapeamento (somente leitura)
├── 2_Atualizar_Agente.ps1       # Script 2: Atualização do Agente.exe
├── 3_Atualizar_AtualizaCL.ps1   # Script 3: Correção de Agente$$$.$$$ e troca do AtualizaCL.exe
└── README.md                    # Documentação do projeto
```

### Estrutura de Pastas Esperada nos Servidores (PODs)
```text
\\Servidor\Share\sistemas\<Nome_Cliente>\AC\<Pasta_Agente>\Agente\
                                                              ├── Agente.exe
                                                              └── AtualizaCL.exe
```

---

## ⚙️ Configuração (`config.txt`)

Antes de executar qualquer script, ajuste os parâmetros no arquivo `config.txt` e salve-o (`Ctrl + S`):

```ini
# Caminhos completos dos novos executaveis de referencia
ArquivoOrigemAgente=C:\Users\tec.pedro\Desktop\AtualizaAgente\Agente.exe
ArquivoOrigemAtualizaCL=C:\Users\tec.pedro\Desktop\AtualizaAgente\AtualizaCL.exe

# Filtros de execucao: aceita "TODOS", um unico item ou varios separados por virgula
FiltroPOD=TODOS
FiltroCliente=TODOS

# Versoes do AC.exe permitidas para receber atualizacao (aceita curinga * ou "TODOS")
VersoesACCompativeis=8.30.2.1
```

| Parâmetro | Descrição | Exemplos de Uso |
| :--- | :--- | :--- |
| `ArquivoOrigemAgente` | Caminho local do novo `Agente.exe`. | `C:\...\Agente.exe` |
| `ArquivoOrigemAtualizaCL` | Caminho local do novo `AtualizaCL.exe`. | `C:\...\AtualizaCL.exe` |
| `FiltroPOD` | Define em quais servidores rodar. | `TODOS` ou `POD1, POD7` |
| `FiltroCliente` | Define em quais pastas de clientes rodar. | `TODOS` ou `Cliente_A, Cliente_B` |
| `VersoesACCompativeis` | Trava de segurança baseada na versão do `AC.exe`. | `8.30.2.1`, `8.30.*` ou `TODOS` |

---

## 🚀 Descrição dos Scripts

### 1. `1_Mapear_Clientes.ps1` (Diagnóstico e Auditoria)
* **Ação:** Somente leitura (não altera nenhum arquivo na rede).
* **O que faz:**
  * Varre os PODs e clientes configurados no `config.txt`.
  * Lê a versão do `AC.exe` e valida se está dentro de `VersoesACCompativeis`.
  * Verifica a versão atual do `Agente.exe` e do `AtualizaCL.exe` comparando com os executáveis da pasta local.
  * Identifica clientes afetados pelo bug `Agente$$$.$$$`.
* **Saída:** Gera `Mapeamento_PODs_YYYYMMDD_HHmm.txt` com o detalhamento por cliente e um **Resumo Geral** no rodapé.

### 2. `2_Atualizar_Agente.ps1` (Atualização do `Agente.exe`)
* **Ação:** Escrita controlada com validação de versão.
* **O que faz:**
  * Ignora clientes que não possuem pasta `AC` ou cuja versão do `AC.exe` seja incompatível.
  * Verifica se o cliente já possui a mesma versão do `Agente.exe` de origem (evitando tráfego de rede desnecessário).
  * Substitui o `Agente.exe` e captura exceções de arquivo em uso (`IOException`) caso o cliente esteja com o sistema aberto.
* **Saída:** Gera `Log_Agente_Sucesso_YYYYMMDD_HHmm.txt` e `Log_Agente_Falhas_YYYYMMDD_HHmm.txt`.

### 3. `3_Atualizar_AtualizaCL.ps1` (Recuperação de Bug e Troca do `AtualizaCL.exe`)
* **Ação:** Correção emergencial e substituição forçada do atualizador.
* **O que faz:**
  * Verifica se existe o arquivo quebrado `Agente$$$.$$$` na pasta do cliente. Caso exista, renomeia-o de volta para `Agente.exe` (mesmo que o cliente esteja em uma versão antiga/incompatível do `AC.exe`).
  * Substitui o `AtualizaCL.exe` pelo arquivo atualizado da pasta do script independentemente da versão anterior.
* **Saída:** Gera `Log_AtualizaCL_Sucesso_YYYYMMDD_HHmm.txt` e `Log_AtualizaCL_Falhas_YYYYMMDD_HHmm.txt`.

---

## ▶️ Como Executar

1. Abra o **PowerShell** com uma conta que possua permissão de leitura e escrita nos compartilhamentos de rede (`\\...\Share`).
2. Navegue até a pasta dos scripts:
   ```powershell
   cd "C:\Users\tec.pedro\Desktop\AtualizaAgente"
   ```
3. *(Caso a execução de scripts esteja restrita na máquina)* Libere temporariamente para a sessão atual:
   ```powershell
   Set-ExecutionPolicy -Scope Process -ExecutionPolicy Bypass
   ```
4. Execute na ordem recomendada:
   ```powershell
   .\1_Mapear_Clientes.ps1
   .\3_Atualizar_AtualizaCL.ps1
   .\2_Atualizar_Agente.ps1
   ```

---

## 🔄 Fluxo Recomendado para Viradas de Versão

1. **Preparação:** Substitua os arquivos `Agente.exe` e `AtualizaCL.exe` na pasta local pelas novas versões fornecidas pela Fortes.
2. **Configuração:** Atualize o campo `VersoesACCompativeis` no `config.txt` e defina `FiltroPOD=POD1` e um cliente piloto em `FiltroCliente` para validação inicial.
3. **Mapeamento:** Rode o `1_Mapear_Clientes.ps1` para conferir o cenário atual.
4. **Execução em Massa:** Altere `FiltroPOD=TODOS` e `FiltroCliente=TODOS`, salve o `config.txt` e execute os scripts `3` e `2`.
5. **Repescagem:** Ao final do expediente (quando os usuários fecham o sistema), execute novamente o `2_Atualizar_Agente.ps1`. O script pulará automaticamente os clientes já atualizados e aplicará a atualização apenas nos que estavam com o arquivo travado em uso.
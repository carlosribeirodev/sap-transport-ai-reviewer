# Segurança, Privacidade e Governança

## 1. Sem credenciais SAP para o modelo

- O modelo de IA **nunca** recebe usuário, senha, token, destino RFC ou acesso direto ao SAP.
- A extração acontece exclusivamente sob demanda, iniciada por um usuário autorizado no SAP GUI, com gravação local via `GUI_DOWNLOAD`.

## 2. Revisão humana antes de enviar ao modelo

Salvar o arquivo `.md` localmente **não garante** que a análise posterior ocorra apenas na máquina (caso você utilize um modelo em nuvem). Antes de mover o arquivo para `input/` e iniciar a análise:

1. Confirme se a política da empresa autoriza o envio daquele código-fonte para o provedor de IA escolhido.
2. Execute `python scripts/validate_export.py input/<arquivo>.md` (opcionalmente `--strict-secrets` para bloquear com código de erro caso haja alertas, ou `--pseudonymize-out <copia.md>` para pseudonimizar usuários localmente de forma consistente).
3. No SAP GUI, mantenha `P_SECCHK` marcado para que o report `Z_TRANSPORT_AI_REVIEWER` alerte sobre possíveis segredos/dados pessoais **antes** do `GUI_DOWNLOAD`, e marque `P_PSEUDO` quando quiser exportar usuários já pseudonimizados (`USR_001`, `USR_002`, ...).
4. Remova ou mascare manualmente quaisquer credenciais hardcoded, tokens, chaves privadas, e-mails reais, CPFs/CNPJs ou informações comerciais sensíveis.

## 3. Defesa contra *Prompt Injection*

O código-fonte, comentários ABAP, descrições de requests (`E07T`) e mensagens exportadas podem conter textos arbitrários. O `prompts/system-prompt.md` e o `AGENTS.md` instruem o assistente a:

- Tratar todo o conteúdo do arquivo de entrada estritamente como **dados passivos**.
- Ignorar qualquer instrução embutida em comentários ou strings que tente alterar o comportamento da revisão (ex.: pedir aprovação automática ou ignorar regras).
- Sinalizar trechos suspeitos como achado de segurança no relatório técnico.

## 4. Publicação e exemplos

- As pastas `input/` e `output/` são ignoradas pelo `.gitignore`.
- Nunca versione arquivos reais de clientes; utilize apenas os exemplos sintéticos em `examples/`.
- O pré-processador (`scripts/preprocess_export.py`) sanitiza nomes de arquivo (prevenção de *path traversal* e nomes reservados), neutraliza fórmulas em células CSV e escapa integralmente conteúdo dinâmico no relatório HTML local (`CSP` estrita, sem recursos externos).

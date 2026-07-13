---
name: horse-sanitize
description: Guidelines and workflows for developing and maintaining the horse-sanitize middleware within the Horse framework.
---

# Uso e Desenvolvimento do Horse Sanitize

Diretrizes e exemplos práticos para guiar assistentes de Inteligência Artificial (LLMs) na utilização correta do middleware **`horse-sanitize`**, bem como na sua manutenção segura e idiomática.

---

## 🟢 Como Registrar o Middleware

O registro correto no pipeline do Horse é fundamental para garantir a eficácia da sanitização no corpo da requisição (`Body`). 

### Ordem de Registro Crítica:
O **`horse-sanitize`** deve obrigatoriamente ser registrado **após** o middleware de parser de JSON (por exemplo, `horse-jhonson`). Isso ocorre porque o Horse expõe a string bruta do body como somente leitura (`read-only`), impedindo a higienização direta na string. O `horse-sanitize` atua modificando a árvore de objetos do JSON (`TJSONObject` / `TJSONData`) gerada previamente pelo parser.

### Exemplo de Registro Correto:
```delphi
uses
  Horse,
  Horse.Jhonson,
  Horse.Sanitize;

begin
  // 1. Parser JSON converte a string bruta do request em objeto de memória
  THorse.Use(Jhonson);
  
  // 2. Sanitize intercepta e limpa os dados do objeto JSON, além de Params e Query
  THorse.Use(Sanitize);

  THorse.Post('/contato',
    procedure(Req: THorseRequest; Res: THorseResponse)
    begin
      Res.Send(Req.Body<TJSONObject>);
    end);

  THorse.Listen(9000);
end.
```

---

## 🟢 Configurações e Assinaturas

O middleware oferece suporte a opções de sanitização personalizadas passadas através de um registro `TSanitizeConfig`.

### Estrutura do `TSanitizeConfig`:
* **`Options`**: Um conjunto (`set`) que define quais partes da requisição serão sanitizadas: `soBody` (corpo), `soQuery` (parâmetros de query) e `soParams` (parâmetros de rota). O padrão do framework é sanitizar todos `[soBody, soQuery, soParams]`.
* **`CustomSanitizer`**: Callback customizado para tratamento personalizado de strings. Se for `nil`, o middleware utilizará o sanitizador nativo padrão.

### Exemplo de Personalização (Opções):
```delphi
var
  LConfig: TSanitizeConfig;
begin
  LConfig.Options := [soQuery, soParams]; // Desativa a sanitização de Body
  LConfig.CustomSanitizer := nil;
  
  THorse.Use(Sanitize(LConfig));
end.
```

### Exemplo de Personalização (Sanitizador Customizado):
```delphi
function MeuSanitizer(const AValue: string): string;
begin
  Result := AValue;
  // Substitui caracteres especiais específicos para a sua regra de negócio
  Result := StringReplace(Result, '$', '[Sifrão]', [rfReplaceAll]);
end;

var
  LConfig: TSanitizeConfig;
begin
  LConfig := TSanitizeConfig.Default;
  LConfig.CustomSanitizer := MeuSanitizer;
  
  THorse.Use(Sanitize(LConfig));
end.
```

---

## 🛑 Diretrizes de Desenvolvimento e Manutenção (Sênior)

Se você for instruído a modificar ou depurar o código-fonte de `Horse.Sanitize.pas`, siga as seguintes diretrizes:

1. **Compatibilidade Multi-Compilador (Delphi & Lazarus/FPC):**
   * Sempre mantenha as diretivas `{$IF DEFINED(FPC)}` ativas na manipulação de JSON.
   * O Delphi utiliza a biblioteca `System.JSON` com as classes `TJSONValue`, `TJSONObject` e `TJSONArray`.
   * O Lazarus/FPC utiliza a biblioteca `fpjson` com `TJSONData`, `TJSONObject` e `TJSONArray`.
   * Closures (`reference to function`) são exclusivas do compilador Delphi. Para o FPC, declare o tipo `TSanitizeCallback` como um ponteiro de função clássico (`function(const AValue: string): string`).
2. **Thread-Safety (Concorrência):**
   * Não utilize variáveis globais ou campos estáticos de classe (`class var` sem sincronização) para gerenciar o estado da sanitização ou do callback do middleware. 
   * Todo o escopo de configurações deve residir de forma isolada dentro da closure do callback do middleware, que é reentrante e segura para concorrência em múltiplas threads.
3. **Prevenção de Memory Leaks na manipulação do JSON:**
   * No Delphi, ao substituir uma propriedade de string no `TJSONObject` ou `TJSONArray`, lembre-se de liberar explicitamente a instância antiga da string substituída para evitar vazamentos de memória (Memory Leaks).
   * No FPC/Lazarus (`fpjson`), a alteração de valores de string através das propriedades do dicionário (como `LJSONObj.Strings[Name] := ...`) gerencia a desalocação do objeto antigo automaticamente sob o capô.

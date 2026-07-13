unit Horse.Sanitize;

{$IF DEFINED(FPC)}
  {$MODE DELPHI}{$H+}
{$ENDIF}

interface

uses
  {$IF DEFINED(FPC)}
    SysUtils, Classes, Generics.Collections, fpjson, jsonparser, StrUtils,
  {$ELSE}
    System.SysUtils, System.Classes, System.Generics.Collections, System.JSON, System.StrUtils,
  {$ENDIF}
  Horse;

type
  TSanitizeOption = (soBody, soQuery, soParams);
  TSanitizeOptions = set of TSanitizeOption;

  {$IF DEFINED(FPC)}
    TSanitizeCallback = function(const AValue: string): string;
  {$ELSE}
    TSanitizeCallback = reference to function(const AValue: string): string;
  {$ENDIF}

  TSanitizeConfig = record
    Options: TSanitizeOptions;
    CustomSanitizer: TSanitizeCallback;
    class function Default: TSanitizeConfig; static;
  end;

// Fábrica do middleware (Retorna a closure adequada)
function Sanitize: THorseCallback; overload;
function Sanitize(const AConfig: TSanitizeConfig): THorseCallback; overload;

// Função padrão de sanitização exposta
function DefaultSanitizer(const AValue: string): string;

// Expor rotinas utilitárias para testes e reuso
procedure SanitizeDictionary(const ADict: TDictionary<string, string>; const ASanitizer: TSanitizeCallback);
{$IF DEFINED(FPC)}
procedure SanitizeJSON(const AJSONData: TJSONData; const ASanitizer: TSanitizeCallback);
{$ELSE}
procedure SanitizeJSON(const AJSONValue: TJSONValue; const ASanitizer: TSanitizeCallback);
{$ENDIF}

implementation

{ Auxiliares de manipulação de string compatíveis com Delphi XE7+ e FPC }

function ReplaceInsensitive(const AInput, AFind, AReplace: string): string;
var
  LPos: Integer;
  LInputUpper, LFindUpper: string;
  LOffset: Integer;
begin
  Result := AInput;
  LFindUpper := UpperCase(AFind);
  LOffset := 1;
  repeat
    LInputUpper := UpperCase(Result);
    {$IF DEFINED(FPC)}
      LPos := PosEx(LFindUpper, LInputUpper, LOffset);
    {$ELSE}
      LPos := System.StrUtils.PosEx(LFindUpper, LInputUpper, LOffset);
    {$ENDIF}
    if LPos > 0 then
    begin
      Delete(Result, LPos, Length(AFind));
      Insert(AReplace, Result, LPos);
      LOffset := LPos + Length(AReplace);
    end;
  until LPos = 0;
end;

function RemoveTagBlock(const AInput, AStartTag, AEndTag: string): string;
var
  LStartPos, LEndPos: Integer;
  LInputUpper, LStartTagUpper, LEndTagUpper: string;
begin
  Result := AInput;
  LStartTagUpper := UpperCase(AStartTag);
  LEndTagUpper := UpperCase(AEndTag);
  
  repeat
    LInputUpper := UpperCase(Result);
    LStartPos := Pos(LStartTagUpper, LInputUpper);
    if LStartPos > 0 then
    begin
      LEndPos := Pos(LEndTagUpper, Copy(LInputUpper, LStartPos + Length(AStartTag), MaxInt));
      if LEndPos > 0 then
      begin
        LEndPos := LStartPos + Length(AStartTag) + LEndPos - 1 + Length(AEndTag);
        Delete(Result, LStartPos, LEndPos - LStartPos);
      end
      else
      begin
        Delete(Result, LStartPos, MaxInt);
      end;
    end;
  until LStartPos = 0;
end;

function RemoveEventAttributes(const AInput: string): string;
const
  EVENTS_TO_REMOVE: array[0..11] of string = (
    'onerror', 'onload', 'onclick', 'onmouseover', 'onfocus',
    'onblur', 'onchange', 'onsubmit', 'onkeydown', 'onkeypress',
    'onkeyup', 'onloadstart'
  );
var
  I: Integer;
begin
  Result := AInput;
  for I := Low(EVENTS_TO_REMOVE) to High(EVENTS_TO_REMOVE) do
  begin
    Result := ReplaceInsensitive(Result, EVENTS_TO_REMOVE[I], 'x-' + EVENTS_TO_REMOVE[I]);
  end;
end;

function DefaultSanitizer(const AValue: string): string;
var
  LValue: string;
begin
  LValue := AValue;
  LValue := RemoveTagBlock(LValue, '<script', '</script>');
  LValue := RemoveTagBlock(LValue, '<iframe', '</iframe>');
  LValue := ReplaceInsensitive(LValue, 'javascript:', '');
  LValue := RemoveEventAttributes(LValue);
  Result := LValue;
end;

{ Sanitização de Dicionários (Query / Params) }

procedure SanitizeDictionary(const ADict: TDictionary<string, string>; const ASanitizer: TSanitizeCallback);
var
  LKey: string;
  LKeys: TList<string>;
begin
  if (ADict = nil) or (ADict.Count = 0) then
    Exit;

  LKeys := TList<string>.Create;
  try
    for LKey in ADict.Keys do
      LKeys.Add(LKey);

    for LKey in LKeys do
      ADict.AddOrSetValue(LKey, ASanitizer(ADict[LKey]));
  finally
    LKeys.Free;
  end;
end;

{ Sanitização Recursiva de JSON }

{$IF DEFINED(FPC)}
procedure SanitizeJSON(const AJSONData: TJSONData; const ASanitizer: TSanitizeCallback);
var
  LJSONObj: TJSONObject;
  LJSONArray: TJSONArray;
  I: Integer;
  LName: string;
  LVal: TJSONData;
begin
  if AJSONData = nil then
    Exit;

  if AJSONData.JSONType = jtObject then
  begin
    LJSONObj := TJSONObject(AJSONData);
    for I := 0 to LJSONObj.Count - 1 do
    begin
      LName := LJSONObj.Names[I];
      LVal := LJSONObj.Items[I];
      if LVal.JSONType = jtString then
        LJSONObj.Strings[LName] := ASanitizer(LVal.AsString)
      else
        SanitizeJSON(LVal, ASanitizer);
    end;
  end
  else if AJSONData.JSONType = jtArray then
  begin
    LJSONArray := TJSONArray(AJSONData);
    for I := 0 to LJSONArray.Count - 1 do
    begin
      LVal := LJSONArray.Items[I];
      if LVal.JSONType = jtString then
        LJSONArray.Strings[I] := ASanitizer(LVal.AsString)
      else
        SanitizeJSON(LVal, ASanitizer);
    end;
  end;
end;
{$ELSE}
procedure SanitizeJSONArray(const AJSONArray: TJSONArray; const ASanitizer: TSanitizeCallback);
var
  LTempList: TList<TJSONValue>;
  LVal: TJSONValue;
begin
  LTempList := TList<TJSONValue>.Create;
  try
    // 1. Remove e processa todos os elementos do array original
    while AJSONArray.Count > 0 do
    begin
      LVal := AJSONArray.Remove(0);
      if LVal is TJSONString then
      begin
        LTempList.Add(TJSONString.Create(ASanitizer(TJSONString(LVal).Value)));
        LVal.Free;
      end
      else
      begin
        SanitizeJSON(LVal, ASanitizer);
        LTempList.Add(LVal);
      end;
    end;

    // 2. Adiciona os elementos de volta ao array original
    for LVal in LTempList do
      AJSONArray.AddElement(LVal);
  finally
    LTempList.Free;
  end;
end;

procedure SanitizeJSON(const AJSONValue: TJSONValue; const ASanitizer: TSanitizeCallback);
var
  LJSONObj: TJSONObject;
  I: Integer;
  LPair: TJSONPair;
  LValue: TJSONValue;
  LName: string;
  LStringKeys: TList<string>;
  LKey: string;
begin
  if AJSONValue = nil then
    Exit;

  if AJSONValue is TJSONObject then
  begin
    LJSONObj := TJSONObject(AJSONValue);
    LStringKeys := TList<string>.Create;
    try
      // 1. Identifica chaves do tipo string e processa recursivamente objetos/arrays
      for I := 0 to LJSONObj.Count - 1 do
      begin
        LPair := LJSONObj.Pairs[I];
        LName := LPair.JsonString.Value;
        LValue := LPair.JsonValue;
        if LValue is TJSONString then
          LStringKeys.Add(LName)
        else
          SanitizeJSON(LValue, ASanitizer);
      end;

      // 2. Substitui os valores do tipo string de forma segura e limpa do TJSONPair removido
      for LKey in LStringKeys do
      begin
        LPair := LJSONObj.RemovePair(LKey);
        try
          LValue := LPair.JsonValue;
          LJSONObj.AddPair(LKey, TJSONString.Create(ASanitizer(TJSONString(LValue).Value)));
        finally
          LPair.Free; // Libera o par antigo por completo, evitando leaks de TJSONPair e TJSONString (chave/valor antigos)
        end;
      end;
    finally
      LStringKeys.Free;
    end;
  end
  else if AJSONValue is TJSONArray then
  begin
    SanitizeJSONArray(TJSONArray(AJSONValue), ASanitizer);
  end;
end;
{$ENDIF}

{ TSanitizeConfig }

class function TSanitizeConfig.Default: TSanitizeConfig;
begin
  Result.Options := [soBody, soQuery, soParams];
  Result.CustomSanitizer := nil;
end;

{ Middlewares }

procedure Middleware(Req: THorseRequest; Res: THorseResponse; Next: {$IF DEFINED(FPC)}TNextProc{$ELSE}TProc{$ENDIF}; const AConfig: TSanitizeConfig);
var
  LSanitizer: TSanitizeCallback;
  LBodyObj: TObject;
begin
  if Assigned(AConfig.CustomSanitizer) then
    LSanitizer := AConfig.CustomSanitizer
  else
    LSanitizer := DefaultSanitizer;

  // 1. Sanitizar Query Parameters
  if soQuery in AConfig.Options then
    SanitizeDictionary(Req.Query.Dictionary, LSanitizer);

  // 2. Sanitizar Route Parameters (Params)
  if soParams in AConfig.Options then
    SanitizeDictionary(Req.Params.Dictionary, LSanitizer);

  // 3. Sanitizar Request Body (se for um objeto JSON associado)
  if soBody in AConfig.Options then
  begin
    LBodyObj := Req.Body<TObject>;
    if Assigned(LBodyObj) then
    begin
      {$IF DEFINED(FPC)}
        if LBodyObj is TJSONData then
          SanitizeJSON(TJSONData(LBodyObj), LSanitizer);
      {$ELSE}
        if LBodyObj is TJSONValue then
          SanitizeJSON(TJSONValue(LBodyObj), LSanitizer);
      {$ENDIF}
    end;
  end;

  Next();
end;

{$IF DEFINED(FPC) AND NOT DEFINED(HORSE_FPC_FUNCTIONREFERENCES)}
var
  SanitizeConfig: TSanitizeConfig;

procedure Callback(Req: THorseRequest; Res: THorseResponse; Next: TNextProc);
begin
  Middleware(Req, Res, Next, SanitizeConfig);
end;
{$ENDIF}

function Sanitize(const AConfig: TSanitizeConfig): THorseCallback;
var
  LConfig: TSanitizeConfig;
{$IF DEFINED(FPC) AND DEFINED(HORSE_FPC_FUNCTIONREFERENCES)}
  procedure InternalCallback(Req: THorseRequest; Res: THorseResponse; Next: TNextProc);
  begin
    Middleware(Req, Res, Next, LConfig);
  end;
{$ENDIF}
begin
  LConfig := AConfig;
  {$IF DEFINED(FPC)}
    {$IF NOT DEFINED(HORSE_FPC_FUNCTIONREFERENCES)}
      SanitizeConfig := LConfig;
      Result := Callback;
    {$ELSE}
      Result := InternalCallback;
    {$ENDIF}
  {$ELSE}
    Result := procedure(Req: THorseRequest; Res: THorseResponse; Next: TProc)
      begin
        Middleware(Req, Res, Next, LConfig);
      end;
  {$ENDIF}
end;

function Sanitize: THorseCallback;
begin
  Result := Sanitize(TSanitizeConfig.Default);
end;

end.

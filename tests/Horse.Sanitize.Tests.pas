unit Horse.Sanitize.Tests;

interface

uses
  DUnitX.TestFramework,
  Horse.Sanitize,
  System.Generics.Collections,
  System.SysUtils,
  System.Classes,
  System.JSON,
  System.Threading,
  System.SyncObjs;

type
  [TestFixture]
  TTestHorseSanitize = class
  public
    [Test]
    procedure TestDirectSanitizerTags;
    [Test]
    procedure TestDirectSanitizerJavascriptUri;
    [Test]
    procedure TestDirectSanitizerInlineEvents;
    [Test]
    procedure TestSanitizeDictionary;
    [Test]
    procedure TestSanitizeJSONObject;
    [Test]
    procedure TestSanitizeJSONArray;
    [Test]
    procedure TestConcurrencySafety;
  end;

implementation

{ TTestHorseSanitize }

procedure TTestHorseSanitize.TestDirectSanitizerTags;
begin
  Assert.AreEqual('', DefaultSanitizer('<script>alert(1)</script>'));
  Assert.AreEqual('texto limpo', DefaultSanitizer('texto <script src="danger.js">conteúdo</script>limpo'));
  Assert.AreEqual('', DefaultSanitizer('<iframe src="malicious.html"></iframe>'));
  Assert.AreEqual('meu ', DefaultSanitizer('meu <iframe src="foo">link')); // Sem fechar iframe deleta até o final
end;

procedure TTestHorseSanitize.TestDirectSanitizerJavascriptUri;
begin
  Assert.AreEqual('alert("xss")', DefaultSanitizer('javascript:alert("xss")'));
  Assert.AreEqual('ALERT("XSS")', DefaultSanitizer('JAVASCRIPT:ALERT("XSS")'));
end;

procedure TTestHorseSanitize.TestDirectSanitizerInlineEvents;
begin
  Assert.AreEqual('<img src="x" x-onerror="alert(1)">', DefaultSanitizer('<img src="x" onerror="alert(1)">'));
  Assert.AreEqual('<body x-onload="execute()">', DefaultSanitizer('<body onload="execute()">'));
end;

procedure TTestHorseSanitize.TestSanitizeDictionary;
var
  LDict: TDictionary<string, string>;
begin
  LDict := TDictionary<string, string>.Create;
  try
    LDict.Add('nome', '<script>alert(1)</script>João');
    LDict.Add('link', 'javascript:alert(2)');
    LDict.Add('evento', '<img src="x" onerror="danger()">');

    SanitizeDictionary(LDict, DefaultSanitizer);

    Assert.AreEqual('João', LDict['nome']);
    Assert.AreEqual('alert(2)', LDict['link']);
    Assert.AreEqual('<img src="x" x-onerror="danger()">', LDict['evento']);
  finally
    LDict.Free;
  end;
end;

procedure TTestHorseSanitize.TestSanitizeJSONObject;
var
  LJSON: TJSONObject;
begin
  LJSON := TJSONObject.Create;
  try
    LJSON.AddPair('nome', '<script>x</script>Pedro');
    LJSON.AddPair('idade', TJSONNumber.Create(30));
    
    // Objeto aninhado
    LJSON.AddPair('endereco', TJSONObject.Create(TJSONPair.Create('rua', 'javascript:alert(1)')));

    SanitizeJSON(LJSON, DefaultSanitizer);

    Assert.AreEqual('Pedro', LJSON.Values['nome'].Value);
    Assert.AreEqual(30, StrToInt(LJSON.Values['idade'].Value));
    Assert.AreEqual('alert(1)', TJSONObject(LJSON.Values['endereco']).Values['rua'].Value);
  finally
    LJSON.Free;
  end;
end;

procedure TTestHorseSanitize.TestSanitizeJSONArray;
var
  LJSON: TJSONArray;
begin
  LJSON := TJSONArray.Create;
  try
    LJSON.Add('<script>danger</script>item1');
    LJSON.Add('item2_limpo');
    LJSON.Add('javascript:item3');

    SanitizeJSON(LJSON, DefaultSanitizer);

    Assert.AreEqual('item1', LJSON.Items[0].Value);
    Assert.AreEqual('item2_limpo', LJSON.Items[1].Value);
    Assert.AreEqual('item3', LJSON.Items[2].Value);
  finally
    LJSON.Free;
  end;
end;

procedure TTestHorseSanitize.TestConcurrencySafety;
const
  NUM_THREADS = 16;
  REQS_PER_THREAD = 100;
var
  LTasks: array[0..NUM_THREADS - 1] of ITask;
  I: Integer;
  LFailed: Boolean;
  LFailMessage: string;
  LFailedCS: TCriticalSection;
begin
  LFailed := False;
  LFailMessage := '';
  LFailedCS := TCriticalSection.Create;
  try
    for I := 0 to NUM_THREADS - 1 do
    begin
      LTasks[I] := System.Threading.TTask.Create(
        procedure
        var
          K: Integer;
          LDirty, LClean: string;
        begin
          for K := 1 to REQS_PER_THREAD do
          begin
            try
              LDirty := Format('<script>thread_%d_req_%d</script>dados_seguros', [K, K]);
              LClean := DefaultSanitizer(LDirty);
              
              if LClean <> 'dados_seguros' then
              begin
                LFailedCS.Enter;
                LFailed := True;
                LFailMessage := Format('Concorrência corrompeu dados de string. Recebido: %s', [LClean]);
                LFailedCS.Leave;
                Break;
              end;
            except
              on E: Exception do
              begin
                LFailedCS.Enter;
                LFailed := True;
                LFailMessage := E.Message;
                LFailedCS.Leave;
                Break;
              end;
            end;
          end;
        end);
      LTasks[I].Start;
    end;

    System.Threading.TTask.WaitForAll(LTasks);
    Assert.IsFalse(LFailed, 'Falha no teste de concorrência: ' + LFailMessage);
  finally
    LFailedCS.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TTestHorseSanitize);

end.

program Sample;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  Horse,
  Horse.Jhonson,
  Horse.Sanitize,
  System.JSON;

begin
  // A ordem de registro de middleware é crucial:
  // Primeiro o parser de JSON (Jhonson) transforma a string brute do Request no objeto TJSONObject.
  // Segundo, o Sanitize intercepta e limpa de forma recursiva o TJSONObject no Body, além de Query e Params.
  THorse.Use(Jhonson);
  THorse.Use(Sanitize);

  // Endpoint que recebe JSON infectado e devolve ele limpo
  THorse.Post('/dados',
    procedure(Req: THorseRequest; Res: THorseResponse)
    var
      LBody: TJSONObject;
    begin
      LBody := Req.Body<TJSONObject>;
      Res.Send<TJSONObject>(LBody);
    end);

  // Endpoint que recebe Query Parameter infectado (ex: ?filtro=<script>alert(1)</script>)
  THorse.Get('/consulta',
    procedure(Req: THorseRequest; Res: THorseResponse)
    begin
      Res.Send('Filtro recebido (limpo): ' + Req.Query['filtro']);
    end);

  // Endpoint que recebe Route Parameter infectado (ex: /usuario/id-com-<script>xss</script>)
  THorse.Get('/usuario/:id',
    procedure(Req: THorseRequest; Res: THorseResponse)
    begin
      Res.Send('ID recebido (limpo): ' + Req.Params['id']);
    end);

  Writeln('Servidor executando em http://localhost:9000');
  THorse.Listen(9000);
end.

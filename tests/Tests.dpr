program Tests;

{$APPTYPE CONSOLE}

uses
  System.SysUtils,
  DUnitX.TestFramework,
  DUnitX.Loggers.Console,
  DUnitX.Loggers.Xml.NUnit,
  Horse.Sanitize in '..\src\Horse.Sanitize.pas',
  Horse.Sanitize.Tests in 'Horse.Sanitize.Tests.pas';

var
  Runner: ITestRunner;
  Results: IRunResults;
  Logger: ITestLogger;
  NunitLogger: ITestLogger;
begin
  try
    ReportMemoryLeaksOnShutdown := True;

    TDUnitX.CheckCommandLine;
    Runner := TDUnitX.CreateRunner;
    Runner.UseRTTI := True;
    Runner.FailsOnNoAsserts := True;

    Logger := TDUnitXConsoleLogger.Create(True);
    Runner.AddLogger(Logger);

    NunitLogger := TDUnitXXMLNUnitFileLogger.Create(TDUnitX.Options.XMLOutputFile);
    Runner.AddLogger(NunitLogger);

    Results := Runner.Execute;
    
    // Halt força o encerramento imediato do processo, liberando recursos 
    // e evitando deadlocks na finalização do thread pool global da TPL no Delphi XE8
    if Results.AllPassed then
      System.Halt(0)
    else
      System.Halt(1);
  except
    on E: Exception do
    begin
      System.Writeln(E.ClassName, ': ', E.Message);
      System.Halt(1);
    end;
  end;
end.

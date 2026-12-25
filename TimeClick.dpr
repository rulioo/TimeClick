program TimeClick;

uses
  Winapi.Windows, Winapi.Messages, System.SysUtils,
  Vcl.Forms,
  uMain in 'uMain.pas';

{$R *.res}

var
  MutexHandle: THandle;
  ExistingWnd: HWND;
  I: Integer;
begin
  MutexHandle := CreateMutex(nil, False, 'Local\TimeClick_SingleInstance');
  if (MutexHandle <> 0) and (GetLastError = ERROR_ALREADY_EXISTS) then
  begin
    // 已有实例在运行：唤醒它的窗口（即使在托盘里）后退出
    ExistingWnd := 0;
    for I := 1 to 20 do
    begin
      ExistingWnd := FindWindow('TMainForm', nil);
      if ExistingWnd <> 0 then Break;
      Sleep(100);
    end;
    if ExistingWnd <> 0 then
      PostMessage(ExistingWnd, WM_APP + 2, 0, 0);
    CloseHandle(MutexHandle);
    Halt;
  end;

  Application.Initialize;
  Application.MainFormOnTaskbar := True;
  Application.Title := 'TimeClick';
  Application.CreateForm(TMainForm, MainForm);
  Application.Run;
end.

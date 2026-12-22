unit uMain;

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, System.SysUtils, System.Classes,
  System.IniFiles, System.DateUtils, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ComCtrls, Vcl.ExtCtrls, Vcl.Menus, Vcl.ImgList;

const
  WM_HOTKEY = $0312;
  WM_TRAYICON = WM_APP + 1;
  WM_SHOW_REQUEST = WM_APP + 2;
  HOTKEY_PICK = 1;
  HOTKEY_TOGGLE = 2;
  FIRE_TOLERANCE_MS = 60000; // 允许定时器/系统迟到的最大毫秒数

type
  TTaskItem = record
    Time: TDateTime;    // 一天内的时间
    X, Y: Integer;
    Note: string;
    LastFired: TDate;   // 上次执行日期，0 表示从未执行
  end;

  TMainForm = class(TForm)
  private
    FListView: TListView;
    FSmallImages: TImageList;
    FClockLabel: TLabel;
    FStateLabel: TLabel;
    FTimeLabel: TLabel;
    FBtnToggle: TButton;
    FEdTime, FEdX, FEdY, FEdNote: TEdit;
    FBtnAdd, FBtnDel, FBtnTest, FBtnPick: TButton;
    FChkRestore: TCheckBox;
    FStatusBar: TStatusBar;
    FTimer: TTimer;
    FTasks: array of TTaskItem;
    FArmed: Boolean;
    FLastClockSecond: Integer;
    FPickDue: TDateTime;
    FPickWaiting: Boolean;
    FTrayAdded: Boolean;
    FNID: TNotifyIconData;
    FPopupMenu: TPopupMenu;
    FMiShow, FMiExit: TMenuItem;
    procedure BuildUI;
    procedure CreateSmallImages;    procedure TimerTick(Sender: TObject);
    procedure BtnToggleClick(Sender: TObject);
    procedure BtnAddClick(Sender: TObject);
    procedure BtnDelClick(Sender: TObject);
    procedure BtnTestClick(Sender: TObject);
    procedure BtnPickClick(Sender: TObject);
    procedure ListItemClick(Sender: TObject);
    procedure TimeLabelClick(Sender: TObject);
    procedure HotKeyMsg(var Msg: TMessage); message WM_HOTKEY;
    procedure WMSize(var Msg: TWMSize); message WM_SIZE;
    procedure TrayMsg(var Msg: TMessage); message WM_TRAYICON;
    procedure ShowReqMsg(var Msg: TMessage); message WM_SHOW_REQUEST;
    procedure MiShowClick(Sender: TObject);
    procedure MiExitClick(Sender: TObject);
    procedure ShowTrayIcon;
    procedure HideTrayIcon;
    procedure RestoreFromTray;
    procedure RefreshList;
    procedure DoClick(X, Y: Integer);
    procedure LoadTasks;
    procedure SaveTasks;
    procedure DeleteTask(Index: Integer);
    procedure SetArmed(AValue: Boolean);
    procedure Log(const S: string);
    procedure UpdateClock;
    procedure UpdateStateLabel;
    procedure CapturePos;
    procedure CancelPick;
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
  end;

var
  MainForm: TMainForm;

implementation

function ParseTimeStr(const S: string; out T: TDateTime): Boolean;
var
  Parts: array[0..2] of Integer;
  I, H, M, Sec: Integer;
  Buf: string;
  P: Integer;
  NumStr: string;
const
  MAXV: array[0..2] of Integer = (23, 59, 59);
begin
  Result := False;
  T := 0;
  Buf := Trim(S);
  if Buf = '' then Exit;
  for I := 1 to Length(Buf) do
    if (Buf[I] = '.') or (Buf[I] = #$FF1A) then // '.' 或全角'：'
      Buf[I] := ':';
  for I := 0 to 2 do Parts[I] := -1;
  P := 0;
  NumStr := '';
  for I := 1 to Length(Buf) + 1 do
  begin
    if (I > Length(Buf)) or (Buf[I] = ':') then
    begin
      if (NumStr = '') or (P > 2) then Exit;
      Parts[P] := StrToIntDef(NumStr, -1);
      if (Parts[P] < 0) or (Parts[P] > MAXV[P]) then Exit;
      Inc(P);
      NumStr := '';
    end
    else if (Buf[I] >= '0') and (Buf[I] <= '9') then
      NumStr := NumStr + Buf[I]
    else
      Exit;
  end;
  if (P < 2) or (P > 3) then Exit;
  H := Parts[0];
  M := Parts[1];
  Sec := 0;
  if P = 3 then Sec := Parts[2];
  T := EncodeTime(H, M, Sec, 0);
  Result := True;
end;

function IniFileName: string;
begin
  Result := ChangeFileExt(Application.ExeName, '.ini');
end;

function DateToIso(D: TDate): string;
begin
  if D <= 0 then
    Result := ''
  else
    Result := FormatDateTime('yyyy-mm-dd', D);
end;

function IsoToDate(const S: string; out D: TDate): Boolean;
var
  Y, M, Day: Integer;
  DT: TDateTime;
begin
  D := 0;
  Result := False;
  if Length(S) < 10 then Exit;
  Y := StrToIntDef(Copy(S, 1, 4), 0);
  M := StrToIntDef(Copy(S, 6, 2), 0);
  Day := StrToIntDef(Copy(S, 9, 2), 0);
  if (Y > 0) and (M > 0) and (Day > 0) then
  begin
    Result := TryEncodeDate(Y, M, Day, DT);
    if Result then D := DT;
  end;
  if not Result then D := 0;
end;

{ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  BuildUI;
  Icon.Handle := CopyIcon(LoadIcon(HInstance, 'MAINICON')); // 窗口/任务栏图标：红色时钟
  LoadTasks;
  RegisterHotKey(Handle, HOTKEY_PICK, 0, VK_F8);
  RegisterHotKey(Handle, HOTKEY_TOGGLE, 0, VK_F9);
  FLastClockSecond := -1;
  UpdateClock;
  RefreshList;
  SetArmed(True);
end;

destructor TMainForm.Destroy;
begin
  HideTrayIcon;
  UnregisterHotKey(Handle, HOTKEY_PICK);
  UnregisterHotKey(Handle, HOTKEY_TOGGLE);
  SaveTasks;
  inherited Destroy;
end;

procedure TMainForm.CreateSmallImages;
var
  Ico: TIcon;
  HIco: HICON;
begin
  FSmallImages := TImageList.Create(Self);
  FSmallImages.Width := 16;
  FSmallImages.Height := 16;
  // 列表“未执行”标记：资源里的红色小钟图标（16x16）
  HIco := LoadImage(HInstance, 'CLOCK16', IMAGE_ICON, 16, 16, LR_DEFAULTCOLOR);
  if HIco <> 0 then
  begin
    Ico := TIcon.Create;
    try
      Ico.Handle := HIco;
      FSmallImages.AddIcon(Ico);
    finally
      Ico.Free;
    end;
  end;
end;

procedure TMainForm.BuildUI;
var
  Lbl: TLabel;
  Col: TListColumn;
begin
  Caption := 'TimeClick - 定时点击工具';
  BorderStyle := bsSingle;
  ClientWidth := 820;
  ClientHeight := 450;
  Position := poScreenCenter;
  Font.Name := 'Microsoft YaHei UI';
  Font.Size := 9;

  FClockLabel := TLabel.Create(Self);
  FClockLabel.Parent := Self;
  FClockLabel.AutoSize := False;
  FClockLabel.SetBounds(16, 14, 300, 28);
  FClockLabel.Font.Size := 12;
  FClockLabel.Font.Style := [fsBold];
  FClockLabel.Caption := '当前时间 --:--:--';

  FStateLabel := TLabel.Create(Self);
  FStateLabel.Parent := Self;
  FStateLabel.AutoSize := False;
  FStateLabel.SetBounds(318, 16, 336, 24);
  FStateLabel.Font.Size := 10;
  FStateLabel.Font.Style := [fsBold];
  FStateLabel.Caption := '';

  FBtnToggle := TButton.Create(Self);
  FBtnToggle.Parent := Self;
  FBtnToggle.SetBounds(660, 10, 144, 34);
  FBtnToggle.Font.Size := 10;
  FBtnToggle.Font.Style := [fsBold];
  FBtnToggle.OnClick := BtnToggleClick;

  CreateSmallImages;

  FListView := TListView.Create(Self);
  FListView.Parent := Self;
  FListView.SetBounds(16, 54, 788, 230);
  FListView.ViewStyle := vsReport;
  FListView.SmallImages := FSmallImages;
  FListView.RowSelect := True;
  FListView.ReadOnly := True;
  FListView.HideSelection := False;
  FListView.GridLines := True;
  FListView.OnClick := ListItemClick;
  Col := FListView.Columns.Add; Col.Caption := '时间'; Col.Width := 90;
  Col := FListView.Columns.Add; Col.Caption := 'X'; Col.Width := 60;
  Col := FListView.Columns.Add; Col.Caption := 'Y'; Col.Width := 60;
  Col := FListView.Columns.Add; Col.Caption := '备注'; Col.Width := 400;
  Col := FListView.Columns.Add; Col.Caption := '状态'; Col.Width := 150;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  Lbl.SetBounds(16, 308, 100, 18);
  Lbl.Caption := '时间(HH:MM:SS)';
  FTimeLabel := Lbl;
  FTimeLabel.Cursor := crHandPoint;
  FTimeLabel.OnClick := TimeLabelClick;

  FEdTime := TEdit.Create(Self);
  FEdTime.Parent := Self;
  FEdTime.SetBounds(120, 302, 100, 24);
  FEdTime.Text := '';

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  Lbl.SetBounds(232, 306, 16, 18);
  Lbl.Caption := 'X:';

  FEdX := TEdit.Create(Self);
  FEdX.Parent := Self;
  FEdX.SetBounds(250, 302, 56, 24);

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  Lbl.SetBounds(316, 306, 16, 18);
  Lbl.Caption := 'Y:';

  FEdY := TEdit.Create(Self);
  FEdY.Parent := Self;
  FEdY.SetBounds(334, 302, 56, 24);

  Lbl := TLabel.Create(Self);
  Lbl.Parent := Self;
  Lbl.SetBounds(402, 306, 36, 18);
  Lbl.Caption := '备注:';

  FEdNote := TEdit.Create(Self);
  FEdNote.Parent := Self;
  FEdNote.SetBounds(440, 302, 364, 24);

  FBtnAdd := TButton.Create(Self);
  FBtnAdd.Parent := Self;
  FBtnAdd.SetBounds(16, 346, 86, 30);
  FBtnAdd.Caption := '添加任务';
  FBtnAdd.OnClick := BtnAddClick;

  FBtnDel := TButton.Create(Self);
  FBtnDel.Parent := Self;
  FBtnDel.SetBounds(112, 346, 96, 30);
  FBtnDel.Caption := '删除选中';
  FBtnDel.OnClick := BtnDelClick;

  FBtnTest := TButton.Create(Self);
  FBtnTest.Parent := Self;
  FBtnTest.SetBounds(218, 346, 86, 30);
  FBtnTest.Caption := '测试点击';
  FBtnTest.OnClick := BtnTestClick;

  FBtnPick := TButton.Create(Self);
  FBtnPick.Parent := Self;
  FBtnPick.SetBounds(314, 346, 150, 30);
  FBtnPick.Caption := '拾取坐标 (F8)';
  FBtnPick.OnClick := BtnPickClick;

  FChkRestore := TCheckBox.Create(Self);
  FChkRestore.Parent := Self;
  FChkRestore.SetBounds(480, 352, 170, 20);
  FChkRestore.Caption := '点击后恢复鼠标位置';

  FStatusBar := TStatusBar.Create(Self);
  FStatusBar.Parent := Self;
  FStatusBar.SimplePanel := True;
  FStatusBar.SimpleText := '';

  FPopupMenu := TPopupMenu.Create(Self);
  FMiShow := TMenuItem.Create(FPopupMenu);
  FMiShow.Caption := '显示主窗口';
  FMiShow.OnClick := MiShowClick;
  FPopupMenu.Items.Add(FMiShow);
  FMiExit := TMenuItem.Create(FPopupMenu);
  FMiExit.Caption := '退出';
  FMiExit.OnClick := MiExitClick;
  FPopupMenu.Items.Add(FMiExit);

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;
  FTimer.Enabled := True;
  FTimer.OnTimer := TimerTick;
end;

procedure TMainForm.Log(const S: string);
begin
  FStatusBar.SimpleText := ' [' + FormatDateTime('hh:nn:ss', Now) + '] ' + S;
end;

procedure TMainForm.UpdateClock;
var
  N: TDateTime;
  SecNow: Integer;
begin
  N := Now;
  SecNow := FormatDateTime('ss', N).ToInteger;
  if SecNow <> FLastClockSecond then
  begin
    FLastClockSecond := SecNow;
    FClockLabel.Caption := '当前时间 ' + FormatDateTime('yyyy-mm-dd hh:nn:ss', N);
    UpdateStateLabel;
  end;
end;

procedure TMainForm.UpdateStateLabel;
var
  I: Integer;
  NowTime, Best, NextTime, Delta: TDateTime;
  HasNext: Boolean;
  Secs: Integer;
  Remain, StateTxt: string;
begin
  if not Assigned(FStateLabel) then Exit;
  if FArmed then
  begin
    FStateLabel.Font.Color := RGB(0, 140, 0);
    StateTxt := '● 运行中';
  end
  else
  begin
    FStateLabel.Font.Color := clRed;
    StateTxt := '○ 已停止';
  end;

  NowTime := TimeOf(Now);
  HasNext := False;
  Best := 0;
  for I := 0 to High(FTasks) do
  begin
    NextTime := FTasks[I].Time;
    if (DateOf(FTasks[I].LastFired) = DateOf(Now)) or (NextTime < NowTime) then
      NextTime := NextTime + 1; // 今天已执行或已过点，算明天
    if (not HasNext) or (NextTime < Best) then
    begin
      Best := NextTime;
      HasNext := True;
    end;
  end;

  if HasNext then
  begin
    Delta := Best - NowTime;
    if Delta < 0 then Delta := 0;
    Secs := Round(Delta * SecsPerDay);
    if Secs >= 3600 then
      Remain := Format('%d小时%02d分%02d秒', [Secs div 3600, (Secs div 60) mod 60, Secs mod 60])
    else
      Remain := Format('%d分%02d秒', [Secs div 60, Secs mod 60]);
    FStateLabel.Caption := Format('%s　下一任务 %s（%s 后）',
      [StateTxt, FormatDateTime('hh:nn:ss', Best), Remain]);
  end
  else
    FStateLabel.Caption := StateTxt + '　暂无任务';
end;

procedure TMainForm.SetArmed(AValue: Boolean);
begin
  FArmed := AValue;
  if FArmed then
  begin
    FBtnToggle.Caption := '■ 停止 (F9)';
    Log('运行中，等待任务时间到达...');
  end
  else
  begin
    FBtnToggle.Caption := '▶ 启动 (F9)';
    Log('已停止，到点将不会执行任务');
  end;
  UpdateStateLabel;
end;

procedure TMainForm.BtnToggleClick(Sender: TObject);
begin
  SetArmed(not FArmed);
end;

procedure TMainForm.CapturePos;
var
  P: TPoint;
begin
  if GetCursorPos(P) then
  begin
    FEdX.Text := IntToStr(P.X);
    FEdY.Text := IntToStr(P.Y);
    Log(Format('已记录坐标 X=%d, Y=%d', [P.X, P.Y]));
  end;
end;

procedure TMainForm.CancelPick;
begin
  FPickWaiting := False;
  FPickDue := 0;
  if Assigned(FBtnPick) then
    FBtnPick.Caption := '拾取坐标 (F8)';
end;

procedure TMainForm.BtnPickClick(Sender: TObject);
begin
  CancelPick;
  FPickWaiting := True;
  FPickDue := IncMillisecond(Now, 3000);
  FBtnPick.Caption := '3 秒后记录鼠标位置...';
  Log('3 秒后记录鼠标位置，请把鼠标移到目标位置...（F8 立即记录）');
end;

procedure TMainForm.BtnAddClick(Sender: TObject);
var
  T: TDateTime;
  X, Y: Integer;
  I: Integer;
begin
  if not ParseTimeStr(FEdTime.Text, T) then
  begin
    ShowMessage('时间格式不正确，请输入如 09:30 或 09:30:15（24 小时制）');
    FEdTime.SetFocus;
    Exit;
  end;
  if not TryStrToInt(Trim(FEdX.Text), X) or not TryStrToInt(Trim(FEdY.Text), Y) then
  begin
    ShowMessage('X / Y 坐标必须是整数，可点“拾取坐标”或按 F8 记录');
    FEdX.SetFocus;
    Exit;
  end;
  if (X < -32000) or (X > 32000) or (Y < -32000) or (Y > 32000) then
  begin
    ShowMessage('X / Y 坐标超出有效范围');
    Exit;
  end;
  // 新任务放在列表最上方
  SetLength(FTasks, Length(FTasks) + 1);
  for I := High(FTasks) downto 1 do
    FTasks[I] := FTasks[I - 1];
  FTasks[0].Time := T;
  FTasks[0].X := X;
  FTasks[0].Y := Y;
  FTasks[0].Note := Trim(FEdNote.Text);
  FTasks[0].LastFired := 0;
  SaveTasks;
  RefreshList;
  if not FArmed then SetArmed(True); // 添加任务后自动开始调度
  if FListView.Items.Count > 0 then
    FListView.Items[0].Selected := True;
  Log(Format('已添加任务：%s 点击 (%d, %d) %s', [FormatDateTime('hh:nn:ss', T), X, Y, Trim(FEdNote.Text)]));
  FEdTime.SetFocus;
end;

procedure TMainForm.BtnDelClick(Sender: TObject);
var
  Idx, NextIdx: Integer;
  It: TListItem;
begin
  Idx := FListView.ItemIndex;
  if Idx < 0 then
  begin
    ShowMessage('请先在列表中选中要删除的任务');
    Exit;
  end;
  DeleteTask(Idx);
  // 选中下一条记录（删除的是最后一条则选中新的最后一条），便于连续点击删除
  if FListView.Items.Count > 0 then
  begin
    if Idx >= FListView.Items.Count then
      NextIdx := FListView.Items.Count - 1
    else
      NextIdx := Idx;
    It := FListView.Items[NextIdx];
    It.Selected := True;
    It.Focused := True;
    It.MakeVisible(False);
  end;
  Log('已删除任务');
end;

procedure TMainForm.BtnTestClick(Sender: TObject);
var
  X, Y: Integer;
begin
  if not TryStrToInt(Trim(FEdX.Text), X) or not TryStrToInt(Trim(FEdY.Text), Y) then
  begin
    ShowMessage('X / Y 坐标必须是整数');
    Exit;
  end;
  Log(Format('测试点击 (%d, %d)...', [X, Y]));
  DoClick(X, Y);
  Log(Format('测试点击完成 (%d, %d)', [X, Y]));
end;

procedure TMainForm.ListItemClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := FListView.ItemIndex;
  if (Idx >= 0) and (Idx < Length(FTasks)) then
  begin
    FEdTime.Text := FormatDateTime('hh:nn:ss', FTasks[Idx].Time);
    FEdX.Text := IntToStr(FTasks[Idx].X);
    FEdY.Text := IntToStr(FTasks[Idx].Y);
    FEdNote.Text := FTasks[Idx].Note;
  end;
end;

procedure TMainForm.TimeLabelClick(Sender: TObject);
var
  AddMin: Integer;
  Target: TDateTime;
begin
  // 当前秒 <=30：取下一分钟 ; 当前秒 >30：取下两分钟；秒位均为 00
  if SecondOf(Now) <= 30 then
    AddMin := 1
  else
    AddMin := 2;
  Target := IncMinute(Now, AddMin);
  FEdTime.Text := FormatDateTime('hh:nn', Target) + ':00';
  Log('已填入时间 ' + FEdTime.Text);
  FEdTime.SetFocus;
end;

procedure TMainForm.RefreshList;
var
  I: Integer;
  It: TListItem;
  StatusStr: string;
begin
  FListView.Items.BeginUpdate;
  try
    FListView.Items.Clear;
    for I := 0 to High(FTasks) do
    begin
      It := FListView.Items.Add;
      It.Caption := FormatDateTime('hh:nn:ss', FTasks[I].Time);
      It.SubItems.Add(IntToStr(FTasks[I].X));
      It.SubItems.Add(IntToStr(FTasks[I].Y));
      It.SubItems.Add(FTasks[I].Note);
      if DateOf(FTasks[I].LastFired) = DateOf(Now) then
      begin
        It.ImageIndex := -1;
        StatusStr := '今日已执行';
      end
      else
      begin
        It.ImageIndex := 0; // 未执行的记录前显示绿色小旗
        StatusStr := '等待';
      end;
      It.SubItems.Add(StatusStr);
    end;
  finally
    FListView.Items.EndUpdate;
  end;
  UpdateStateLabel;
end;

procedure TMainForm.DeleteTask(Index: Integer);
var
  I: Integer;
begin
  if (Index < 0) or (Index >= Length(FTasks)) then Exit;
  for I := Index to High(FTasks) - 1 do
    FTasks[I] := FTasks[I + 1];
  SetLength(FTasks, Length(FTasks) - 1);
  SaveTasks;
  RefreshList;
end;

procedure TMainForm.DoClick(X, Y: Integer);
var
  Old, Cur: TPoint;
  Restore: Boolean;
begin
  Restore := FChkRestore.Checked;
  if Restore then
    GetCursorPos(Old);
  SetCursorPos(X, Y);
  Sleep(50);
  GetCursorPos(Cur);
  if (Cur.X <> X) or (Cur.Y <> Y) then
  begin
    SetCursorPos(X, Y);
    Sleep(50);
  end;
  mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0);
  Sleep(40);
  mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0);
  Sleep(150); // 等目标程序处理完点击再恢复鼠标位置
  if Restore then
    SetCursorPos(Old.X, Old.Y);
end;

procedure TMainForm.TimerTick(Sender: TObject);
var
  NowDT: TDateTime;
  Today: TDate;
  NowTime: TDateTime;
  I: Integer;
  AnyFired: Boolean;
begin
  UpdateClock;

  if FPickWaiting and (Now >= FPickDue) then
  begin
    CancelPick;
    CapturePos;
  end;

  if not FArmed then Exit;

  NowDT := Now;
  Today := DateOf(NowDT);
  NowTime := TimeOf(NowDT);
  AnyFired := False;
  for I := 0 to High(FTasks) do
  begin
    if (DateOf(FTasks[I].LastFired) <> Today) and
       (NowTime >= FTasks[I].Time) and
       ((NowTime - FTasks[I].Time) * MSecsPerDay <= FIRE_TOLERANCE_MS) then
    begin
      FTasks[I].LastFired := Today;
      AnyFired := True;
      DoClick(FTasks[I].X, FTasks[I].Y);
      if I < FListView.Items.Count then
      begin
        FListView.Items[I].ImageIndex := -1; // 已执行，去掉绿色小旗
        FListView.Items[I].SubItems[3] := '已点击 ' + FormatDateTime('hh:nn:ss', NowTime);
      end;
      Log(Format('已执行任务：%s 点击 (%d, %d) %s',
        [FormatDateTime('hh:nn:ss', FTasks[I].Time), FTasks[I].X, FTasks[I].Y, FTasks[I].Note]));
    end;
  end;
  if AnyFired then
    SaveTasks; // 立即落盘，意外退出后重新打开仍能知道今日已执行
end;

procedure TMainForm.HotKeyMsg(var Msg: TMessage);
begin
  if Msg.WParam = HOTKEY_PICK then
  begin
    CancelPick;
    CapturePos;
  end
  else if Msg.WParam = HOTKEY_TOGGLE then
    SetArmed(not FArmed);
end;

procedure TMainForm.WMSize(var Msg: TWMSize);
begin
  if Msg.SizeType = SIZE_MINIMIZED then
  begin
    Hide;
    ShowTrayIcon;
  end;
end;

procedure TMainForm.TrayMsg(var Msg: TMessage);
begin
  case Msg.LParam of
    WM_LBUTTONDBLCLK:
      RestoreFromTray;
    WM_RBUTTONUP:
      begin
        SetForegroundWindow(Handle);
        FPopupMenu.Popup(Mouse.CursorPos.X, Mouse.CursorPos.Y);
        PostMessage(Handle, WM_NULL, 0, 0);
      end;
  end;
end;

procedure TMainForm.ShowReqMsg(var Msg: TMessage);
begin
  // 另一个实例启动时通知我们唤醒窗口
  RestoreFromTray;
end;

procedure TMainForm.MiShowClick(Sender: TObject);
begin
  RestoreFromTray;
end;

procedure TMainForm.MiExitClick(Sender: TObject);
begin
  Close;
end;

procedure TMainForm.ShowTrayIcon;
begin
  if FTrayAdded then Exit;
  FillChar(FNID, SizeOf(FNID), 0);
  FNID.cbSize := SizeOf(FNID);
  FNID.Wnd := Handle;
  FNID.uID := 1;
  FNID.uFlags := NIF_MESSAGE or NIF_ICON or NIF_TIP;
  FNID.uCallbackMessage := WM_TRAYICON;
  FNID.hIcon := LoadIcon(HInstance, 'MAINICON');
  if FNID.hIcon = 0 then
    FNID.hIcon := LoadIcon(0, IDI_APPLICATION);
  StrPLCopy(FNID.szTip, 'TimeClick - 定时点击工具', High(FNID.szTip));
  FTrayAdded := Shell_NotifyIcon(NIM_ADD, @FNID);
end;

procedure TMainForm.HideTrayIcon;
begin
  if FTrayAdded then
  begin
    Shell_NotifyIcon(NIM_DELETE, @FNID);
    FTrayAdded := False;
  end;
end;

procedure TMainForm.RestoreFromTray;
begin
  HideTrayIcon;
  Show;
  WindowState := wsNormal;
  SetForegroundWindow(Handle);
  BringToFront;
end;

procedure TMainForm.LoadTasks;
var
  Ini: TIniFile;
  Cnt, I, X, Y: Integer;
  T: TDateTime;
  TS, S: string;
  LF: TDate;
begin
  SetLength(FTasks, 0);
  FChkRestore.Checked := True;
  if not FileExists(IniFileName) then Exit;
  Ini := TIniFile.Create(IniFileName);
  try
    FChkRestore.Checked := Ini.ReadInteger('General', 'RestoreCursor', 1) <> 0;
    Cnt := Ini.ReadInteger('General', 'Count', 0);
    for I := 0 to Cnt - 1 do
    begin
      TS := Ini.ReadString('Task' + IntToStr(I), 'Time', '');
      X := Ini.ReadInteger('Task' + IntToStr(I), 'X', 0);
      Y := Ini.ReadInteger('Task' + IntToStr(I), 'Y', 0);
      S := Ini.ReadString('Task' + IntToStr(I), 'Note', '');
      if ParseTimeStr(TS, T) then
      begin
        SetLength(FTasks, Length(FTasks) + 1);
        FTasks[High(FTasks)].Time := T;
        FTasks[High(FTasks)].X := X;
        FTasks[High(FTasks)].Y := Y;
        FTasks[High(FTasks)].Note := S;
        IsoToDate(Ini.ReadString('Task' + IntToStr(I), 'LastFired', ''), LF);
        FTasks[High(FTasks)].LastFired := LF;
      end;
    end;
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveTasks;
var
  Ini: TIniFile;
  Sections: TStringList;
  I: Integer;
begin
  try
    Ini := TIniFile.Create(IniFileName);
    try
      Sections := TStringList.Create;
      try
        Ini.ReadSections(Sections);
        for I := 0 to Sections.Count - 1 do
          if Copy(Sections[I], 1, 4) = 'Task' then
            Ini.EraseSection(Sections[I]);
      finally
        Sections.Free;
      end;
      Ini.WriteInteger('General', 'RestoreCursor', Ord(FChkRestore.Checked));
      Ini.WriteInteger('General', 'Count', Length(FTasks));
      for I := 0 to High(FTasks) do
      begin
        Ini.WriteString('Task' + IntToStr(I), 'Time', FormatDateTime('hh:nn:ss', FTasks[I].Time));
        Ini.WriteInteger('Task' + IntToStr(I), 'X', FTasks[I].X);
        Ini.WriteInteger('Task' + IntToStr(I), 'Y', FTasks[I].Y);
        Ini.WriteString('Task' + IntToStr(I), 'Note', FTasks[I].Note);
        Ini.WriteString('Task' + IntToStr(I), 'LastFired', DateToIso(FTasks[I].LastFired));
      end;
    finally
      Ini.Free;
    end;
  except
    // INI 保存失败时不影响使用
  end;
end;

end.

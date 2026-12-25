unit uMain;

interface

uses
  Winapi.Windows, Winapi.Messages, Winapi.ShellAPI, System.SysUtils, System.Classes,
  System.Types, System.IniFiles, System.DateUtils, System.UITypes,
  Vcl.Graphics, Vcl.Controls, Vcl.Forms, Vcl.Dialogs, Vcl.StdCtrls,
  Vcl.ComCtrls, Vcl.ExtCtrls, Vcl.Menus, Vcl.ImgList;

const
  WM_HOTKEY = $0312;
  WM_TRAYICON = WM_APP + 1;
  WM_SHOW_REQUEST = WM_APP + 2;
  HOTKEY_PICK = 1;
  HOTKEY_TOGGLE = 2;
  HOTKEY_ADD = 3;
  HOTKEY_APPEND = 4;
  LLMHF_INJECTED = $00000001;
  LLKHF_INJECTED = $00000010;
  MOD_SHIFT = 1;
  MOD_CTRL = 2;
  MOD_ALT = 4;
  MOD_WIN = 8;
  MOUSEEVENTF_VIRTUALDESK = $4000;
  FIRE_TOLERANCE_MS = 60000; // 允许定时器/系统迟到的最大毫秒数

type
  TPointArray = array of TPoint;

  TOpKind = (opLeft, opDouble, opRight, opDrag, opKey); // 单击/双击/右键/拖拽/键盘按键
  TMouseOp = record
    Kind: TOpKind;
    X, Y: Integer;        // 点击/拖拽起点坐标；键盘操作时 X=虚拟键码, Y=修饰键掩码
    EndX, EndY: Integer;  // 拖拽终点
    DurationMs: Integer;  // 拖拽持续时间
    DelayMs: Integer;     // 距上一个操作的时间差（毫秒）
  end;
  TMouseOpArray = array of TMouseOp;

  TSeqTemplate = record
    Name: string;
    Note: string;
    IntervalMs: Integer;
    Points: TPointArray;
  end;

  TOpsTemplate = record
    Name: string;
    Ops: TMouseOpArray;
  end;

  TTaskItem = record
    Time: TDateTime;    // 一天内的时间
    X, Y: Integer;      // 单点任务坐标；序列任务为首个点
    Note: string;
    LastFired: TDate;   // 上次执行日期，0 表示从未执行
    IsSeq: Boolean;     // True = 连续点击序列任务
    IntervalMs: Integer;// 序列任务相邻两次点击的间隔（毫秒）
    Points: TPointArray;// 序列任务的点击点列表
    IsOps: Boolean;     // True = 屏幕操作序列任务（单击/双击/右键+时间差）
    Ops: TMouseOpArray; // 屏幕操作序列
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
    FBtnAdd, FBtnDel, FBtnTest, FBtnPick, FBtnAdv: TButton;
    FChkRestore: TCheckBox;
    FAdvVisible: Boolean;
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
    // 连续点击（序列）录制相关
    FPageControl: TPageControl;
    FTabSeq, FTabOps: TTabSheet;
    FListPoints: TListBox;
    FComboSeq: TComboBox;
    FBtnRecord, FBtnAppend, FBtnUndo, FBtnClear, FBtnSaveSeq: TButton;
    FBtnSaveLib, FBtnUpdateLib, FBtnDelLib, FBtnRunNow, FBtnGenTime: TButton;
    FEdInterval: TEdit;
    FSeqPoints: TPointArray;      // 录制中的点位
    FSeqLib: array of TSeqTemplate; // 已保存的序列库（独立管理）
    FRecording: Boolean;
    FAppendDue: TDateTime;
    FAppendWaiting: Boolean;
    FActiveSeq: TPointArray;      // 正在执行的序列（副本，避免列表变化影响）
    FActiveSeqIdx: Integer;
    FActiveSeqInterval: Integer;
    FActiveSeqTaskIdx: Integer;   // 关联的列表任务索引，-1 表示手动“立即执行”
    FActiveSeqRunning: Boolean;
    FActiveSeqDue: TDateTime;
    FSuppressCombo: Boolean;
    // 屏幕操作录制（单击/双击/右键 + 时间差）相关
    FListOps: TListBox;
    FComboOps: TComboBox;
    FBtnOpsRec, FBtnOpsRunNow, FBtnOpsUndo, FBtnOpsClear, FBtnOpsSaveTask, FBtnOpsGenTime: TButton;
    FBtnOpsSaveLib, FBtnOpsUpdateLib, FBtnOpsDelLib: TButton;
    FChkOpsAppend: TCheckBox;
    FOpsLib: array of TOpsTemplate; // 已存动作配置库
    FSuppressOpsCombo: Boolean;
    FOps: TMouseOpArray;
    FOpsRecording: Boolean;
    FOpsLastTick: DWORD;
    FOpsPendingValid: Boolean;
    FOpsPendingTick: DWORD;
    FActiveOps: TMouseOpArray;
    FActiveOpsIdx: Integer;
    FActiveOpsTaskIdx: Integer;
    FActiveOpsRunning: Boolean;
    FActiveOpsDue: TDateTime;
    FLeftDown: Boolean;
    FDownPendingIdx: Integer;
    FDownTick: DWORD;
    FDownX, FDownY: Integer;
    FDragging: Boolean;
    procedure BuildUI;
    procedure CreateSmallImages;
    procedure TimerTick(Sender: TObject);
    procedure BtnToggleClick(Sender: TObject);
    procedure BtnAddClick(Sender: TObject);
    procedure BtnDelClick(Sender: TObject);
    procedure BtnTestClick(Sender: TObject);
    procedure BtnPickClick(Sender: TObject);
    procedure BtnRecordClick(Sender: TObject);
    procedure BtnAppendClick(Sender: TObject);
    procedure BtnUndoClick(Sender: TObject);
    procedure BtnClearClick(Sender: TObject);
    procedure BtnSaveSeqClick(Sender: TObject);
    procedure BtnGenTimeClick(Sender: TObject);
    procedure BtnSaveLibClick(Sender: TObject);
    procedure BtnUpdateLibClick(Sender: TObject);
    procedure BtnDelLibClick(Sender: TObject);
    procedure BtnRunNowClick(Sender: TObject);
    procedure ComboSeqChange(Sender: TObject);
    procedure StartSequence(const Pts: TPointArray; AInterval: Integer; ATaskIdx: Integer);
    procedure RefreshLibCombo(SelectIdx: Integer = -1);
    procedure SaveSeqLib;
    procedure LoadSeqLib;
    procedure FillTimeAuto;
    procedure HandleOpsLeftDown(X, Y: Integer; Tick: DWORD);
    procedure HandleOpsLeftUp(X, Y: Integer; Tick: DWORD);
    procedure HandleOpsMove(X, Y: Integer);
    procedure HandleOpsRightDown(X, Y: Integer; Tick: DWORD);
    procedure HandleOpsKeyDown(VK: Integer; Tick: DWORD);
    procedure AddOpsEvent(Kind: TOpKind; X, Y: Integer; Tick: DWORD);
    procedure AddKeyOp(VK: Integer; Tick: DWORD);
    procedure DoKeyClick(VK, Mods: Integer);
    procedure MouseAbsMove(X, Y: Integer);
    procedure RefreshOpsList;
    procedure StartOpsRecording;
    procedure StopOpsRecording;
    procedure BtnOpsRecClick(Sender: TObject);
    procedure BtnOpsUndoClick(Sender: TObject);
    procedure BtnOpsClearClick(Sender: TObject);
    procedure BtnOpsRunNowClick(Sender: TObject);
    procedure BtnOpsSaveTaskClick(Sender: TObject);
    procedure BtnOpsGenTimeClick(Sender: TObject);
    procedure BtnOpsSaveLibClick(Sender: TObject);
    procedure BtnOpsUpdateLibClick(Sender: TObject);
    procedure BtnOpsDelLibClick(Sender: TObject);
    procedure ComboOpsChange(Sender: TObject);
    procedure RefreshOpsCombo(SelectIdx: Integer = -1);
    procedure SaveOpsLib;
    procedure LoadOpsLib;
    procedure BtnAdvClick(Sender: TObject);
    procedure StartOps(const Ops: TMouseOpArray; ATaskIdx: Integer);
    procedure DoOpClick(const Op: TMouseOp);
    procedure AddSeqPoint(X, Y: Integer);
    procedure AddSeqPointAtCursor;
    procedure RefreshPointsList;
    procedure ClearSeqPoints;
    procedure StartRecording;
    procedure StopRecording;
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

function PointsToStr(const Pts: TPointArray): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Pts) do
  begin
    if I > 0 then Result := Result + ';';
    Result := Result + Format('%d,%d', [Pts[I].X, Pts[I].Y]);
  end;
end;

procedure StrToPoints(const S: string; out Pts: TPointArray);
var
  I, C: Integer;
  Seg: string;
  X, Y: Integer;
begin
  SetLength(Pts, 0);
  Seg := '';
  for I := 1 to Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = ';') then
    begin
      if Seg <> '' then
      begin
        C := Pos(',', Seg);
        if C > 0 then
        begin
          X := StrToIntDef(Copy(Seg, 1, C - 1), 0);
          Y := StrToIntDef(Copy(Seg, C + 1, Length(Seg)), 0);
          SetLength(Pts, Length(Pts) + 1);
          Pts[High(Pts)] := Point(X, Y);
        end;
      end;
      Seg := '';
    end
    else
      Seg := Seg + S[I];
  end;
end;

function KeyName(VK: Integer): string;
var
  Scan: DWORD;
  LP: LPARAM;
  Buf: array[0..63] of Char;
begin
  Scan := MapVirtualKey(VK, 0);
  LP := LPARAM(Scan shl 16);
  if ((VK >= VK_PRIOR) and (VK <= VK_DOWN)) or (VK = VK_INSERT) or (VK = VK_DELETE) or
     (VK = VK_LWIN) or (VK = VK_RWIN) then
    LP := LP or $01000000; // 扩展键
  if GetKeyNameText(LP, Buf, 64) > 0 then
    Result := Buf
  else
    Result := 'VK' + IntToHex(VK, 2);
end;

function ModsText(Mods: Integer): string;
begin
  Result := '';
  if (Mods and MOD_CTRL) <> 0 then Result := Result + 'Ctrl+';
  if (Mods and MOD_ALT) <> 0 then Result := Result + 'Alt+';
  if (Mods and MOD_SHIFT) <> 0 then Result := Result + 'Shift+';
  if (Mods and MOD_WIN) <> 0 then Result := Result + 'Win+';
end;

function OpToDisplay(const Op: TMouseOp): string;
begin
  case Op.Kind of
    opDouble: Result := Format('双击 (%d, %d)', [Op.X, Op.Y]);
    opRight: Result := Format('右键 (%d, %d)', [Op.X, Op.Y]);
    opDrag: Result := Format('拖拽 (%d, %d) → (%d, %d) 耗时%dms',
      [Op.X, Op.Y, Op.EndX, Op.EndY, Op.DurationMs]);
    opKey: Result := '按键 ' + ModsText(Op.Y) + KeyName(Op.X);
  else
    Result := Format('单击 (%d, %d)', [Op.X, Op.Y]);
  end;
end;

function OpKindToCode(Kind: TOpKind): Integer;
begin
  case Kind of
    opDouble: Result := 2;
    opRight: Result := 3;
    opDrag: Result := 4;
    opKey: Result := 5;
  else
    Result := 1;
  end;
end;

function CodeToOpKind(Code: Integer): TOpKind;
begin
  case Code of
    2: Result := opDouble;
    3: Result := opRight;
    4: Result := opDrag;
    5: Result := opKey;
  else
    Result := opLeft;
  end;
end;

function OpsToStr(const Ops: TMouseOpArray): string;
var
  I: Integer;
begin
  Result := '';
  for I := 0 to High(Ops) do
  begin
    if I > 0 then Result := Result + ';';
    case Ops[I].Kind of
      opDrag:
        Result := Result + Format('4,%d,%d,%d,%d,%d,%d',
          [Ops[I].X, Ops[I].Y, Ops[I].DelayMs, Ops[I].EndX, Ops[I].EndY, Ops[I].DurationMs]);
      opKey:
        Result := Result + Format('5,%d,%d,%d',
          [Ops[I].X, Ops[I].Y, Ops[I].DelayMs]);
    else
      Result := Result + Format('%d,%d,%d,%d',
        [OpKindToCode(Ops[I].Kind), Ops[I].X, Ops[I].Y, Ops[I].DelayMs]);
    end;
  end;
end;

procedure StrToOps(const S: string; out Ops: TMouseOpArray);
var
  I: Integer;
  Seg: string;
  Parts: array[0..7] of Integer;

  procedure ParseSeg(const A: string);
  var
    J, P, N: Integer;
    Op: TMouseOp;
  begin
    for J := 0 to 7 do Parts[J] := 0;
    P := 1;
    N := 0;
    for J := 1 to Length(A) + 1 do
      if (J > Length(A)) or (A[J] = ',') then
      begin
        if N <= 7 then Parts[N] := StrToIntDef(Copy(A, P, J - P), 0);
        Inc(N);
        P := J + 1;
      end;
    FillChar(Op, SizeOf(Op), 0);
    case Parts[0] of
      4:
        if N >= 7 then
        begin
          Op.Kind := opDrag;
          Op.X := Parts[1];
          Op.Y := Parts[2];
          Op.DelayMs := Parts[3];
          Op.EndX := Parts[4];
          Op.EndY := Parts[5];
          Op.DurationMs := Parts[6];
        end
        else Exit;
      5:
        if N >= 4 then
        begin
          Op.Kind := opKey;
          Op.X := Parts[1]; // 虚拟键码
          Op.Y := Parts[2]; // 修饰键掩码
          Op.DelayMs := Parts[3];
        end
        else Exit;
    else
      if N >= 4 then // kind,x,y,delay
      begin
        Op.Kind := CodeToOpKind(Parts[0]);
        Op.X := Parts[1];
        Op.Y := Parts[2];
        Op.DelayMs := Parts[3];
      end
      else Exit;
    end;
    if Op.DelayMs < 0 then Op.DelayMs := 0;
    if Op.DurationMs < 0 then Op.DurationMs := 0;
    SetLength(Ops, Length(Ops) + 1);
    Ops[High(Ops)] := Op;
  end;

begin
  SetLength(Ops, 0);
  Seg := '';
  for I := 1 to Length(S) + 1 do
  begin
    if (I > Length(S)) or (S[I] = ';') then
    begin
      if Seg <> '' then ParseSeg(Seg);
      Seg := '';
    end
    else
      Seg := Seg + S[I];
  end;
end;

var
  GMouseHook: HHOOK = 0;
  GKeyHook: HHOOK = 0;
  GKeyDownState: array[0..255] of Boolean;
  GRecForm: TMainForm = nil;

function PointOnOwnWindow(const P: TPoint): Boolean;
var
  HW: HWND;
  PID: DWORD;
begin
  Result := False;
  HW := WindowFromPoint(P);
  if HW = 0 then Exit;
  PID := 0;
  GetWindowThreadProcessId(HW, @PID);
  Result := (PID = GetCurrentProcessId);
end;

function MouseHookProc(nCode: Integer; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
type
  PMSLL = ^TMSLL;
  TMSLL = record
    pt: TPoint;
    mouseData: DWORD;
    flags: DWORD;
    time: DWORD;
    dwExtraInfo: ULONG_PTR;
  end;
var
  P: TPoint;
  Flags: DWORD;
  Tick: DWORD;
  Replaying: Boolean;
begin
  if (nCode >= 0) and (GRecForm <> nil) then
  begin
    P := PMSLL(lParam)^.pt;
    Flags := PMSLL(lParam)^.flags;
    Tick := GetTickCount;
    // 只在回放进行时忽略本程序自身注入的模拟事件（避免把回放点击录进去）；
    // 用户通过远程桌面等产生的注入事件仍需要被记录
    Replaying := GRecForm.FActiveOpsRunning or GRecForm.FActiveSeqRunning;
    if not (((Flags and LLMHF_INJECTED) <> 0) and Replaying) then
    begin
      if GRecForm.FRecording and (wParam = WM_LBUTTONDOWN) then
      begin
        if not PointOnOwnWindow(P) then
          GRecForm.AddSeqPoint(P.X, P.Y);
      end
      else if GRecForm.FOpsRecording then
      begin
        case wParam of
          WM_LBUTTONDOWN:
            if not PointOnOwnWindow(P) then
              GRecForm.HandleOpsLeftDown(P.X, P.Y, Tick);
          WM_LBUTTONUP:
            GRecForm.HandleOpsLeftUp(P.X, P.Y, Tick);
          WM_MOUSEMOVE:
            GRecForm.HandleOpsMove(P.X, P.Y);
          WM_RBUTTONDOWN:
            if not PointOnOwnWindow(P) then
              GRecForm.HandleOpsRightDown(P.X, P.Y, Tick);
        end;
      end;
    end;
  end;
  Result := CallNextHookEx(GMouseHook, nCode, wParam, lParam);
end;

function KeyboardHookProc(nCode: Integer; wParam: WPARAM; lParam: LPARAM): LRESULT; stdcall;
type
  PKBDLL = ^TKBDLL;
  TKBDLL = record
    vkCode: DWORD;
    scanCode: DWORD;
    flags: DWORD;
    time: DWORD;
    dwExtraInfo: ULONG_PTR;
  end;
var
  K: PKBDLL;
  VK: Integer;
  FG: HWND;
  PID: DWORD;
  Replaying: Boolean;
begin
  if (nCode >= 0) and (GRecForm <> nil) and GRecForm.FOpsRecording then
  begin
    K := PKBDLL(lParam);
    VK := Integer(K.vkCode);
    if (VK >= 0) and (VK <= 255) then
    begin
      if (wParam = WM_KEYDOWN) or (wParam = WM_SYSKEYDOWN) then
      begin
        if not GKeyDownState[VK] then // 忽略按住不放的自动重复
        begin
          GKeyDownState[VK] := True;
          Replaying := GRecForm.FActiveOpsRunning or GRecForm.FActiveSeqRunning;
          if not (((K.flags and LLKHF_INJECTED) <> 0) and Replaying) then
          begin
            // 焦点在本程序窗口内（例如正在编辑时间/备注）时不记录键盘
            FG := GetForegroundWindow;
            PID := 0;
            if FG <> 0 then GetWindowThreadProcessId(FG, @PID);
            if PID <> GetCurrentProcessId then
              GRecForm.HandleOpsKeyDown(VK, GetTickCount);
          end;
        end;
      end
      else if (wParam = WM_KEYUP) or (wParam = WM_SYSKEYUP) then
        GKeyDownState[VK] := False;
    end;
  end;
  Result := CallNextHookEx(GKeyHook, nCode, wParam, lParam);
end;

{ TMainForm }

constructor TMainForm.Create(AOwner: TComponent);
begin
  inherited CreateNew(AOwner);
  GRecForm := Self;
  FActiveSeqTaskIdx := -1;
  FActiveSeqRunning := False;
  FActiveOpsTaskIdx := -1;
  FActiveOpsRunning := False;
  FRecording := False;
  FOpsRecording := False;
  BuildUI;
  Icon.Handle := CopyIcon(LoadIcon(HInstance, 'MAINICON')); // 窗口/任务栏图标：红色时钟
  LoadTasks;
  LoadSeqLib;
  RefreshLibCombo(-1);
  LoadOpsLib;
  RefreshOpsCombo(-1);
  RegisterHotKey(Handle, HOTKEY_PICK, 0, VK_F8);
  RegisterHotKey(Handle, HOTKEY_TOGGLE, 0, VK_F10);
  RegisterHotKey(Handle, HOTKEY_ADD, 0, VK_F9);
  RegisterHotKey(Handle, HOTKEY_APPEND, 0, VK_F7);
  FLastClockSecond := -1;
  UpdateClock;
  RefreshList;
  SetArmed(True);
end;

destructor TMainForm.Destroy;
begin
  if GMouseHook <> 0 then
  begin
    UnhookWindowsHookEx(GMouseHook);
    GMouseHook := 0;
  end;
  if GKeyHook <> 0 then
  begin
    UnhookWindowsHookEx(GKeyHook);
    GKeyHook := 0;
  end;
  GRecForm := nil;
  HideTrayIcon;
  UnregisterHotKey(Handle, HOTKEY_PICK);
  UnregisterHotKey(Handle, HOTKEY_TOGGLE);
  UnregisterHotKey(Handle, HOTKEY_ADD);
  UnregisterHotKey(Handle, HOTKEY_APPEND);
  SaveSeqLib;
  SaveOpsLib;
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
  ClientHeight := 404;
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
  FBtnAdd.Caption := '添加任务 (F9)';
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
  FChkRestore.SetBounds(470, 352, 160, 20);
  FChkRestore.Caption := '点击后恢复鼠标位置';

  FStatusBar := TStatusBar.Create(Self);
  FStatusBar.Parent := Self;
  FStatusBar.SimplePanel := True;
  FStatusBar.SimpleText := '';

  // ---- 下方模式区：选项卡（连续点击序列 / 动作录制） ----
  FPageControl := TPageControl.Create(Self);
  FPageControl.Parent := Self;
  FPageControl.SetBounds(16, 386, 788, 262);

  // ---- 选项卡1：连续点击序列 ----
  FTabSeq := TTabSheet.Create(FPageControl);
  FTabSeq.PageControl := FPageControl;
  FTabSeq.Caption := '连续点击序列';

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FTabSeq;
  Lbl.SetBounds(12, 12, 56, 18);
  Lbl.Caption := '已存序列:';

  FComboSeq := TComboBox.Create(Self);
  FComboSeq.Parent := FTabSeq;
  FComboSeq.SetBounds(70, 8, 268, 24);
  FComboSeq.Style := csDropDownList;
  FComboSeq.OnChange := ComboSeqChange;

  FBtnSaveLib := TButton.Create(Self);
  FBtnSaveLib.Parent := FTabSeq;
  FBtnSaveLib.SetBounds(346, 8, 86, 28);
  FBtnSaveLib.Caption := '保存新序列';
  FBtnSaveLib.OnClick := BtnSaveLibClick;

  FBtnUpdateLib := TButton.Create(Self);
  FBtnUpdateLib.Parent := FTabSeq;
  FBtnUpdateLib.SetBounds(436, 8, 76, 28);
  FBtnUpdateLib.Caption := '更新序列';
  FBtnUpdateLib.OnClick := BtnUpdateLibClick;

  FBtnDelLib := TButton.Create(Self);
  FBtnDelLib.Parent := FTabSeq;
  FBtnDelLib.SetBounds(516, 8, 76, 28);
  FBtnDelLib.Caption := '删除序列';
  FBtnDelLib.OnClick := BtnDelLibClick;

  FBtnRunNow := TButton.Create(Self);
  FBtnRunNow.Parent := FTabSeq;
  FBtnRunNow.SetBounds(602, 8, 116, 28);
  FBtnRunNow.Caption := '立即执行序列';
  FBtnRunNow.OnClick := BtnRunNowClick;

  FListPoints := TListBox.Create(Self);
  FListPoints.Parent := FTabSeq;
  FListPoints.SetBounds(12, 44, 250, 180);
  FListPoints.TabStop := False;

  FBtnRecord := TButton.Create(Self);
  FBtnRecord.Parent := FTabSeq;
  FBtnRecord.SetBounds(274, 44, 128, 28);
  FBtnRecord.Caption := '● 录制点击';
  FBtnRecord.OnClick := BtnRecordClick;

  FBtnAppend := TButton.Create(Self);
  FBtnAppend.Parent := FTabSeq;
  FBtnAppend.SetBounds(274, 78, 128, 28);
  FBtnAppend.Caption := '追加坐标 (F7)';
  FBtnAppend.OnClick := BtnAppendClick;

  FBtnUndo := TButton.Create(Self);
  FBtnUndo.Parent := FTabSeq;
  FBtnUndo.SetBounds(408, 44, 84, 28);
  FBtnUndo.Caption := '撤销末点';
  FBtnUndo.OnClick := BtnUndoClick;

  FBtnClear := TButton.Create(Self);
  FBtnClear.Parent := FTabSeq;
  FBtnClear.SetBounds(408, 78, 84, 28);
  FBtnClear.Caption := '清空';
  FBtnClear.OnClick := BtnClearClick;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FTabSeq;
  Lbl.SetBounds(508, 46, 76, 18);
  Lbl.Caption := '间隔(毫秒):';

  FEdInterval := TEdit.Create(Self);
  FEdInterval.Parent := FTabSeq;
  FEdInterval.SetBounds(508, 70, 56, 24);
  FEdInterval.Text := '500';

  FBtnSaveSeq := TButton.Create(Self);
  FBtnSaveSeq.Parent := FTabSeq;
  FBtnSaveSeq.SetBounds(584, 44, 180, 30);
  FBtnSaveSeq.Caption := '保存为定时任务';
  FBtnSaveSeq.OnClick := BtnSaveSeqClick;

  FBtnGenTime := TButton.Create(Self);
  FBtnGenTime.Parent := FTabSeq;
  FBtnGenTime.SetBounds(584, 80, 110, 28);
  FBtnGenTime.Caption := '生成时间';
  FBtnGenTime.OnClick := BtnGenTimeClick;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FTabSeq;
  Lbl.AutoSize := False;
  Lbl.SetBounds(508, 112, 258, 60);
  Lbl.WordWrap := True;
  Lbl.Font.Size := 8;
  Lbl.Font.Color := clGray;
  Lbl.Caption := '“生成时间”：秒≤30 填下一分钟、>30 填下两分钟，秒位 00；“保存为定时任务”使用上方的时间/备注。';

  // ---- 选项卡2：动作录制（鼠标操作序列） ----
  FTabOps := TTabSheet.Create(FPageControl);
  FTabOps.PageControl := FPageControl;
  FTabOps.Caption := '动作录制（屏幕操作）';

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FTabOps;
  Lbl.SetBounds(12, 12, 60, 18);
  Lbl.Caption := '已存动作:';

  FComboOps := TComboBox.Create(Self);
  FComboOps.Parent := FTabOps;
  FComboOps.SetBounds(74, 8, 250, 24);
  FComboOps.Style := csDropDownList;
  FComboOps.OnChange := ComboOpsChange;

  FBtnOpsSaveLib := TButton.Create(Self);
  FBtnOpsSaveLib.Parent := FTabOps;
  FBtnOpsSaveLib.SetBounds(330, 8, 86, 28);
  FBtnOpsSaveLib.Caption := '保存新动作';
  FBtnOpsSaveLib.OnClick := BtnOpsSaveLibClick;

  FBtnOpsUpdateLib := TButton.Create(Self);
  FBtnOpsUpdateLib.Parent := FTabOps;
  FBtnOpsUpdateLib.SetBounds(420, 8, 76, 28);
  FBtnOpsUpdateLib.Caption := '更新动作';
  FBtnOpsUpdateLib.OnClick := BtnOpsUpdateLibClick;

  FBtnOpsDelLib := TButton.Create(Self);
  FBtnOpsDelLib.Parent := FTabOps;
  FBtnOpsDelLib.SetBounds(500, 8, 76, 28);
  FBtnOpsDelLib.Caption := '删除动作';
  FBtnOpsDelLib.OnClick := BtnOpsDelLibClick;

  FBtnOpsRunNow := TButton.Create(Self);
  FBtnOpsRunNow.Parent := FTabOps;
  FBtnOpsRunNow.SetBounds(580, 8, 104, 28);
  FBtnOpsRunNow.Caption := '立即执行';
  FBtnOpsRunNow.OnClick := BtnOpsRunNowClick;

  FBtnOpsRec := TButton.Create(Self);
  FBtnOpsRec.Parent := FTabOps;
  FBtnOpsRec.SetBounds(12, 42, 128, 28);
  FBtnOpsRec.Caption := '● 录制操作';
  FBtnOpsRec.OnClick := BtnOpsRecClick;

  FChkOpsAppend := TCheckBox.Create(Self);
  FChkOpsAppend.Parent := FTabOps;
  FChkOpsAppend.SetBounds(146, 46, 72, 20);
  FChkOpsAppend.Caption := '追加录制';

  FBtnOpsUndo := TButton.Create(Self);
  FBtnOpsUndo.Parent := FTabOps;
  FBtnOpsUndo.SetBounds(222, 42, 80, 28);
  FBtnOpsUndo.Caption := '撤销末条';
  FBtnOpsUndo.OnClick := BtnOpsUndoClick;

  FBtnOpsClear := TButton.Create(Self);
  FBtnOpsClear.Parent := FTabOps;
  FBtnOpsClear.SetBounds(306, 42, 64, 28);
  FBtnOpsClear.Caption := '清空';
  FBtnOpsClear.OnClick := BtnOpsClearClick;

  FBtnOpsSaveTask := TButton.Create(Self);
  FBtnOpsSaveTask.Parent := FTabOps;
  FBtnOpsSaveTask.SetBounds(376, 42, 170, 30);
  FBtnOpsSaveTask.Caption := '保存为定时任务';
  FBtnOpsSaveTask.OnClick := BtnOpsSaveTaskClick;

  FBtnOpsGenTime := TButton.Create(Self);
  FBtnOpsGenTime.Parent := FTabOps;
  FBtnOpsGenTime.SetBounds(552, 42, 104, 28);
  FBtnOpsGenTime.Caption := '生成时间';
  FBtnOpsGenTime.OnClick := BtnOpsGenTimeClick;

  FListOps := TListBox.Create(Self);
  FListOps.Parent := FTabOps;
  FListOps.SetBounds(12, 78, 756, 120);
  FListOps.TabStop := False;

  Lbl := TLabel.Create(Self);
  Lbl.Parent := FTabOps;
  Lbl.AutoSize := False;
  Lbl.SetBounds(12, 202, 756, 32);
  Lbl.WordWrap := True;
  Lbl.Font.Size := 8;
  Lbl.Font.Color := clGray;
  Lbl.Caption := '录制鼠标单击/双击/右键/拖拽及键盘按键（含操作间隔）；TimeClick 窗口内的点击与键盘输入不会记录。保存/执行使用上方的时间与备注。';

  FPageControl.ActivePage := FTabOps; // 高级模式默认显示“动作录制”页签

  // ---- 默认隐藏高级功能，点“高级操作”展开 ----
  FBtnTest.Visible := False;
  FBtnPick.Visible := False;
  FChkRestore.Visible := False;
  FPageControl.Visible := False;
  FAdvVisible := False;

  FBtnAdv := TButton.Create(Self);
  FBtnAdv.Parent := Self;
  FBtnAdv.SetBounds(664, 346, 140, 30);
  FBtnAdv.Caption := '高级操作 ▼';
  FBtnAdv.OnClick := BtnAdvClick;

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
  if not FArmed then
  begin
    FActiveSeqRunning := False; // 停止时中止正在执行的序列
    FActiveSeqTaskIdx := -1;
    FActiveOpsRunning := False;
    FActiveOpsTaskIdx := -1;
  end;
  if FArmed then
  begin
    FBtnToggle.Caption := '■ 停止 (F10)';
    Log('运行中，等待任务时间到达...');
  end
  else
  begin
    FBtnToggle.Caption := '→ 启动 (F10)';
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

procedure TMainForm.RefreshPointsList;
var
  I: Integer;
begin
  FListPoints.Items.BeginUpdate;
  try
    FListPoints.Items.Clear;
    for I := 0 to High(FSeqPoints) do
      FListPoints.Items.Add(Format('%d. (%d, %d)', [I + 1, FSeqPoints[I].X, FSeqPoints[I].Y]));
  finally
    FListPoints.Items.EndUpdate;
  end;
end;

procedure TMainForm.ClearSeqPoints;
begin
  SetLength(FSeqPoints, 0);
  RefreshPointsList;
end;

procedure TMainForm.AddSeqPoint(X, Y: Integer);
begin
  SetLength(FSeqPoints, Length(FSeqPoints) + 1);
  FSeqPoints[High(FSeqPoints)] := Point(X, Y);
  RefreshPointsList;
  FListPoints.ItemIndex := FListPoints.Items.Count - 1;
  Log(Format('已记录点击点 #%d (%d, %d)', [Length(FSeqPoints), X, Y]));
end;

procedure TMainForm.AddSeqPointAtCursor;
var
  P: TPoint;
begin
  if GetCursorPos(P) then
    AddSeqPoint(P.X, P.Y);
end;

procedure TMainForm.StartRecording;
begin
  if FOpsRecording then StopOpsRecording;
  if GMouseHook = 0 then
  begin
    GMouseHook := SetWindowsHookEx(WH_MOUSE_LL, @MouseHookProc, HInstance, 0);
    if GMouseHook = 0 then
    begin
      ShowMessage('鼠标钩子安装失败，无法录制点击');
      Exit;
    end;
  end;
  FRecording := True;
  FBtnRecord.Caption := '■ 停止录制';
  Log('录制中：在其他程序中依次点击要记录的位置；回到本窗口点“停止录制”结束');
end;

procedure TMainForm.StopRecording;
begin
  FRecording := False;
  if (not FOpsRecording) and (GMouseHook <> 0) then
  begin
    UnhookWindowsHookEx(GMouseHook);
    GMouseHook := 0;
  end;
  FBtnRecord.Caption := '● 录制点击';
  Log(Format('录制结束，共记录 %d 个点击点', [Length(FSeqPoints)]));
end;

procedure TMainForm.BtnRecordClick(Sender: TObject);
begin
  if FRecording then
    StopRecording
  else
    StartRecording;
end;

procedure TMainForm.BtnAppendClick(Sender: TObject);
begin
  FAppendWaiting := True;
  FAppendDue := IncMillisecond(Now, 3000);
  FBtnAppend.Caption := '3 秒后追加...';
  Log('3 秒后将把鼠标位置追加到序列末尾（F7 立即追加）');
end;

procedure TMainForm.BtnUndoClick(Sender: TObject);
begin
  if Length(FSeqPoints) > 0 then
  begin
    SetLength(FSeqPoints, Length(FSeqPoints) - 1);
    RefreshPointsList;
    Log('已撤销最后一个点');
  end;
end;

procedure TMainForm.BtnClearClick(Sender: TObject);
begin
  ClearSeqPoints;
  Log('已清空序列点位');
end;

procedure TMainForm.BtnSaveSeqClick(Sender: TObject);
var
  T: TDateTime;
  Interval, I: Integer;
begin
  if Length(FSeqPoints) = 0 then
  begin
    ShowMessage('还没有记录点击位置，请先“录制点击”或用“追加坐标 (F7)”添加点位');
    Exit;
  end;
  if not ParseTimeStr(FEdTime.Text, T) then
  begin
    ShowMessage('时间格式不正确，请输入如 09:30 或 09:30:15（24 小时制）');
    FEdTime.SetFocus;
    Exit;
  end;
  if not TryStrToInt(Trim(FEdInterval.Text), Interval) or (Interval < 0) or (Interval > 3600000) then
  begin
    ShowMessage('间隔必须是 0 ~ 3600000 之间的整数（毫秒）');
    FEdInterval.SetFocus;
    Exit;
  end;
  // 新任务放在列表最上方
  SetLength(FTasks, Length(FTasks) + 1);
  for I := High(FTasks) downto 1 do
    FTasks[I] := FTasks[I - 1];
  FTasks[0].Time := T;
  FTasks[0].IsSeq := True;
  FTasks[0].IntervalMs := Interval;
  FTasks[0].Points := Copy(FSeqPoints, 0, Length(FSeqPoints));
  FTasks[0].X := FTasks[0].Points[0].X;
  FTasks[0].Y := FTasks[0].Points[0].Y;
  FTasks[0].Note := Trim(FEdNote.Text);
  FTasks[0].LastFired := 0;
  FTasks[0].IsOps := False;
  FTasks[0].Ops := nil;
  ClearSeqPoints;
  SaveTasks;
  RefreshList;
  if not FArmed then SetArmed(True);
  if FListView.Items.Count > 0 then
    FListView.Items[0].Selected := True;
  Log(Format('已保存序列任务：%s %d 个点，间隔 %d ms %s',
    [FormatDateTime('hh:nn:ss', T), Length(FTasks[0].Points), Interval, Trim(FEdNote.Text)]));
  FEdTime.SetFocus;
end;

procedure TMainForm.BtnGenTimeClick(Sender: TObject);
begin
  FillTimeAuto;
  Log('已生成时间 ' + FEdTime.Text);
  FEdTime.SetFocus;
end;

procedure TMainForm.StartSequence(const Pts: TPointArray; AInterval: Integer; ATaskIdx: Integer);
begin
  if Length(Pts) = 0 then Exit;
  FActiveSeq := Copy(Pts, 0, Length(Pts));
  FActiveSeqInterval := AInterval;
  FActiveSeqTaskIdx := ATaskIdx;
  FActiveSeqRunning := True;
  if (ATaskIdx >= 0) and (ATaskIdx < FListView.Items.Count) then
  begin
    FListView.Items[ATaskIdx].ImageIndex := -1;
    FListView.Items[ATaskIdx].SubItems[3] := Format('执行中 1/%d', [Length(FActiveSeq)]);
  end;
  DoClick(FActiveSeq[0].X, FActiveSeq[0].Y);
  if Length(FActiveSeq) <= 1 then
  begin
    if (ATaskIdx >= 0) and (ATaskIdx < FListView.Items.Count) then
      FListView.Items[ATaskIdx].SubItems[3] :=
        Format('已点击 %s (%d点)', [FormatDateTime('hh:nn:ss', Now), Length(FActiveSeq)]);
    FActiveSeqRunning := False;
    FActiveSeqTaskIdx := -1;
  end
  else
  begin
    FActiveSeqIdx := 1;
    FActiveSeqDue := Now + FActiveSeqInterval / MSecsPerDay;
  end;
end;

procedure TMainForm.BtnRunNowClick(Sender: TObject);
var
  Interval: Integer;
begin
  if Length(FSeqPoints) = 0 then
  begin
    ShowMessage('当前序列没有点位：请先录制/追加坐标，或在“已存序列”下拉框或任务列表里选择已存序列');
    Exit;
  end;
  if not TryStrToInt(Trim(FEdInterval.Text), Interval) or (Interval < 0) or (Interval > 3600000) then
  begin
    ShowMessage('间隔必须是 0 ~ 3600000 之间的整数（毫秒）');
    FEdInterval.SetFocus;
    Exit;
  end;
  Log(Format('立即执行序列：%d 个点，间隔 %d ms', [Length(FSeqPoints), Interval]));
  StartSequence(FSeqPoints, Interval, -1);
end;

procedure TMainForm.RefreshLibCombo(SelectIdx: Integer = -1);
var
  I: Integer;
begin
  FSuppressCombo := True;
  try
    FComboSeq.Items.BeginUpdate;
    try
      FComboSeq.Items.Clear;
      for I := 0 to High(FSeqLib) do
        FComboSeq.Items.Add(Format('%s（%d点，间隔%dms）',
          [FSeqLib[I].Name, Length(FSeqLib[I].Points), FSeqLib[I].IntervalMs]));
    finally
      FComboSeq.Items.EndUpdate;
    end;
    if (SelectIdx >= 0) and (SelectIdx < FComboSeq.Items.Count) then
      FComboSeq.ItemIndex := SelectIdx
    else
      FComboSeq.ItemIndex := -1;
  finally
    FSuppressCombo := False;
  end;
end;

procedure TMainForm.ComboSeqChange(Sender: TObject);
var
  Idx: Integer;
begin
  if FSuppressCombo then Exit;
  Idx := FComboSeq.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FSeqLib)) then Exit;
  FSeqPoints := Copy(FSeqLib[Idx].Points, 0, Length(FSeqLib[Idx].Points));
  RefreshPointsList;
  FEdInterval.Text := IntToStr(FSeqLib[Idx].IntervalMs);
  FEdNote.Text := FSeqLib[Idx].Note;
  Log(Format('已载入序列“%s”：%d 个点，间隔 %d ms（可编辑后“更新序列”或“立即执行序列”）',
    [FSeqLib[Idx].Name, Length(FSeqLib[Idx].Points), FSeqLib[Idx].IntervalMs]));
end;

procedure TMainForm.BtnSaveLibClick(Sender: TObject);
var
  Interval, I, N, Tries: Integer;
  Name: string;
  Exists: Boolean;
begin
  if Length(FSeqPoints) = 0 then
  begin
    ShowMessage('当前序列没有点位：请先录制/追加坐标，或从“已存序列”选择后再保存');
    Exit;
  end;
  if not TryStrToInt(Trim(FEdInterval.Text), Interval) or (Interval < 0) or (Interval > 3600000) then
  begin
    ShowMessage('间隔必须是 0 ~ 3600000 之间的整数（毫秒）');
    FEdInterval.SetFocus;
    Exit;
  end;
  // 自动命名：序列N（避免重名）
  N := Length(FSeqLib) + 1;
  Tries := 0;
  repeat
    Name := Format('序列%d', [N]);
    Exists := False;
    for I := 0 to High(FSeqLib) do
      if FSeqLib[I].Name = Name then
      begin
        Exists := True;
        Break;
      end;
    if Exists then Inc(N);
    Inc(Tries);
  until (not Exists) or (Tries > 10000);

  SetLength(FSeqLib, Length(FSeqLib) + 1);
  FSeqLib[High(FSeqLib)].Name := Name;
  FSeqLib[High(FSeqLib)].Note := Trim(FEdNote.Text);
  FSeqLib[High(FSeqLib)].IntervalMs := Interval;
  FSeqLib[High(FSeqLib)].Points := Copy(FSeqPoints, 0, Length(FSeqPoints));
  SaveSeqLib;
  RefreshLibCombo(High(FSeqLib));
  Log(Format('已保存序列“%s”：%d 个点，间隔 %d ms', [Name, Length(FSeqPoints), Interval]));
end;

procedure TMainForm.BtnUpdateLibClick(Sender: TObject);
var
  Idx, Interval: Integer;
begin
  Idx := FComboSeq.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FSeqLib)) then
  begin
    ShowMessage('请先在“已存序列”下拉框中选中要更新的序列');
    Exit;
  end;
  if Length(FSeqPoints) = 0 then
  begin
    ShowMessage('当前序列没有点位，无法更新');
    Exit;
  end;
  if not TryStrToInt(Trim(FEdInterval.Text), Interval) or (Interval < 0) or (Interval > 3600000) then
  begin
    ShowMessage('间隔必须是 0 ~ 3600000 之间的整数（毫秒）');
    FEdInterval.SetFocus;
    Exit;
  end;
  FSeqLib[Idx].Note := Trim(FEdNote.Text);
  FSeqLib[Idx].IntervalMs := Interval;
  FSeqLib[Idx].Points := Copy(FSeqPoints, 0, Length(FSeqPoints));
  SaveSeqLib;
  RefreshLibCombo(Idx);
  Log(Format('已更新序列“%s”：%d 个点，间隔 %d ms',
    [FSeqLib[Idx].Name, Length(FSeqPoints), Interval]));
end;

procedure TMainForm.BtnDelLibClick(Sender: TObject);
var
  Idx, I: Integer;
begin
  Idx := FComboSeq.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FSeqLib)) then
  begin
    ShowMessage('请先在“已存序列”下拉框中选中要删除的序列');
    Exit;
  end;
  for I := Idx to High(FSeqLib) - 1 do
    FSeqLib[I] := FSeqLib[I + 1];
  SetLength(FSeqLib, Length(FSeqLib) - 1);
  SaveSeqLib;
  RefreshLibCombo(-1);
  Log('已删除序列');
end;

procedure TMainForm.LoadSeqLib;
var
  Ini: TIniFile;
  Cnt, I, Interval: Integer;
  Pts: TPointArray;
begin
  SetLength(FSeqLib, 0);
  if not FileExists(IniFileName) then Exit;
  Ini := TIniFile.Create(IniFileName);
  try
    Cnt := Ini.ReadInteger('General', 'SeqCount', 0);
    for I := 0 to Cnt - 1 do
    begin
      StrToPoints(Ini.ReadString('SeqLib' + IntToStr(I), 'Points', ''), Pts);
      if Length(Pts) = 0 then Continue;
      Interval := Ini.ReadInteger('SeqLib' + IntToStr(I), 'Interval', 500);
      if Interval < 0 then Interval := 0;
      SetLength(FSeqLib, Length(FSeqLib) + 1);
      FSeqLib[High(FSeqLib)].Name := Ini.ReadString('SeqLib' + IntToStr(I), 'Name', '序列' + IntToStr(I + 1));
      FSeqLib[High(FSeqLib)].Note := Ini.ReadString('SeqLib' + IntToStr(I), 'Note', '');
      FSeqLib[High(FSeqLib)].IntervalMs := Interval;
      FSeqLib[High(FSeqLib)].Points := Pts;
    end;
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveSeqLib;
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
          if Copy(Sections[I], 1, 6) = 'SeqLib' then
            Ini.EraseSection(Sections[I]);
      finally
        Sections.Free;
      end;
      Ini.WriteInteger('General', 'SeqCount', Length(FSeqLib));
      for I := 0 to High(FSeqLib) do
      begin
        Ini.WriteString('SeqLib' + IntToStr(I), 'Name', FSeqLib[I].Name);
        Ini.WriteString('SeqLib' + IntToStr(I), 'Note', FSeqLib[I].Note);
        Ini.WriteInteger('SeqLib' + IntToStr(I), 'Interval', FSeqLib[I].IntervalMs);
        Ini.WriteString('SeqLib' + IntToStr(I), 'Points', PointsToStr(FSeqLib[I].Points));
      end;
    finally
      Ini.Free;
    end;
  except
    // INI 保存失败时不影响使用
  end;
end;

procedure TMainForm.RefreshOpsList;
var
  I: Integer;
begin
  FListOps.Items.BeginUpdate;
  try
    FListOps.Items.Clear;
    for I := 0 to High(FOps) do
      FListOps.Items.Add(Format('%d. 延时 %d ms  %s',
        [I + 1, FOps[I].DelayMs, OpToDisplay(FOps[I])]));
  finally
    FListOps.Items.EndUpdate;
  end;
end;

procedure TMainForm.AddOpsEvent(Kind: TOpKind; X, Y: Integer; Tick: DWORD);
var
  Delay: Integer;
begin
  if FOpsLastTick = 0 then
    Delay := 0
  else
    Delay := Integer(Tick - FOpsLastTick);
  if Delay < 0 then Delay := 0;
  FOpsLastTick := Tick;
  SetLength(FOps, Length(FOps) + 1);
  FillChar(FOps[High(FOps)], SizeOf(TMouseOp), 0);
  FOps[High(FOps)].Kind := Kind;
  FOps[High(FOps)].X := X;
  FOps[High(FOps)].Y := Y;
  FOps[High(FOps)].DelayMs := Delay;
  RefreshOpsList;
  FListOps.ItemIndex := FListOps.Items.Count - 1;
  Log(Format('已记录操作 #%d：%s，距上次 %d ms',
    [Length(FOps), OpToDisplay(FOps[High(FOps)]), Delay]));
end;

procedure TMainForm.HandleOpsLeftDown(X, Y: Integer; Tick: DWORD);
var
  Idx: Integer;
  DblTime: DWORD;
  CX, CY: Integer;
begin
  FLeftDown := True;
  Idx := High(FOps);
  if FOpsPendingValid and (Idx >= 0) and (FOps[Idx].Kind = opLeft) then
  begin
    DblTime := DWORD(GetDoubleClickTime);
    CX := GetSystemMetrics(SM_CXDOUBLECLK);
    CY := GetSystemMetrics(SM_CYDOUBLECLK);
    if (DWORD(Tick - FOpsPendingTick) <= DblTime) and
       (Abs(X - FOps[Idx].X) <= CX div 2) and (Abs(Y - FOps[Idx].Y) <= CY div 2) then
    begin
      FOps[Idx].Kind := opDouble; // 合并为双击，保留首次点击的延时
      FOpsPendingValid := False;
      FDownPendingIdx := -1;
      FDragging := False;
      RefreshOpsList;
      Log(Format('操作 #%d 识别为双击 (%d, %d)', [Idx + 1, FOps[Idx].X, FOps[Idx].Y]));
      Exit;
    end;
  end;
  AddOpsEvent(opLeft, X, Y, Tick);
  FDownPendingIdx := High(FOps);
  FDownTick := Tick;
  FDownX := X;
  FDownY := Y;
  FDragging := False;
  FOpsPendingValid := True;
  FOpsPendingTick := Tick;
end;

procedure TMainForm.HandleOpsMove(X, Y: Integer);
begin
  if FLeftDown and (not FDragging) and (FDownPendingIdx >= 0) and
     (FDownPendingIdx < Length(FOps)) then
  begin
    if (Abs(X - FDownX) > GetSystemMetrics(SM_CXDRAG)) or
       (Abs(Y - FDownY) > GetSystemMetrics(SM_CYDRAG)) then
      FDragging := True;
  end;
end;

procedure TMainForm.HandleOpsLeftUp(X, Y: Integer; Tick: DWORD);
var
  Idx: Integer;
begin
  FLeftDown := False;
  if (FDownPendingIdx >= 0) and (FDownPendingIdx < Length(FOps)) and
     (FDragging or
      (Abs(X - FDownX) > GetSystemMetrics(SM_CXDRAG)) or
      (Abs(Y - FDownY) > GetSystemMetrics(SM_CYDRAG))) then
  begin
    Idx := FDownPendingIdx;
    FOps[Idx].Kind := opDrag;
    FOps[Idx].EndX := X;
    FOps[Idx].EndY := Y;
    FOps[Idx].DurationMs := Integer(Tick - FDownTick);
    if FOps[Idx].DurationMs < 0 then FOps[Idx].DurationMs := 0;
    FOpsPendingValid := False; // 拖拽后不应再被当成双击第一击
    if Idx = High(FOps) then
    begin
      FListOps.Items[Idx] := Format('%d. 延时 %d ms  %s',
        [Idx + 1, FOps[Idx].DelayMs, OpToDisplay(FOps[Idx])]);
      Log(Format('操作 #%d 识别为拖拽：%s', [Idx + 1, OpToDisplay(FOps[Idx])]));
    end
    else
      RefreshOpsList;
  end;
  FDragging := False;
  FDownPendingIdx := -1;
end;

procedure TMainForm.HandleOpsRightDown(X, Y: Integer; Tick: DWORD);
begin
  FOpsPendingValid := False;
  FDragging := False;
  FDownPendingIdx := -1;
  AddOpsEvent(opRight, X, Y, Tick);
end;

procedure TMainForm.HandleOpsKeyDown(VK: Integer; Tick: DWORD);
begin
  // 单独的修饰键不单独记录，其状态会体现在组合键的掩码里
  case VK of
    VK_SHIFT, VK_LSHIFT, VK_RSHIFT, VK_CONTROL, VK_LCONTROL, VK_RCONTROL,
    VK_MENU, VK_LMENU, VK_RMENU, VK_LWIN, VK_RWIN, VK_CAPITAL, VK_NUMLOCK, VK_SCROLL:
      Exit;
  end;
  AddKeyOp(VK, Tick);
end;

procedure TMainForm.AddKeyOp(VK: Integer; Tick: DWORD);
var
  Delay, Mods: Integer;
  Op: TMouseOp;
begin
  if FOpsLastTick = 0 then
    Delay := 0
  else
    Delay := Integer(Tick - FOpsLastTick);
  if Delay < 0 then Delay := 0;
  FOpsLastTick := Tick;
  Mods := 0;
  if (GetKeyState(VK_SHIFT) and $8000) <> 0 then Mods := Mods or MOD_SHIFT;
  if (GetKeyState(VK_CONTROL) and $8000) <> 0 then Mods := Mods or MOD_CTRL;
  if (GetKeyState(VK_MENU) and $8000) <> 0 then Mods := Mods or MOD_ALT;
  if ((GetKeyState(VK_LWIN) and $8000) <> 0) or ((GetKeyState(VK_RWIN) and $8000) <> 0) then
    Mods := Mods or MOD_WIN;
  FillChar(Op, SizeOf(Op), 0);
  Op.Kind := opKey;
  Op.X := VK;
  Op.Y := Mods;
  Op.DelayMs := Delay;
  SetLength(FOps, Length(FOps) + 1);
  FOps[High(FOps)] := Op;
  RefreshOpsList;
  FListOps.ItemIndex := FListOps.Items.Count - 1;
  Log(Format('已记录操作 #%d：%s，距上次 %d ms',
    [Length(FOps), OpToDisplay(Op), Delay]));
end;

procedure TMainForm.StartOpsRecording;
begin
  if FRecording then StopRecording;
  if GMouseHook = 0 then
  begin
    GMouseHook := SetWindowsHookEx(WH_MOUSE_LL, @MouseHookProc, HInstance, 0);
    if GMouseHook = 0 then
    begin
      ShowMessage('鼠标钩子安装失败，无法录制操作');
      Exit;
    end;
  end;
  if GKeyHook = 0 then
  begin
    GKeyHook := SetWindowsHookEx(WH_KEYBOARD_LL, @KeyboardHookProc, HInstance, 0);
    if GKeyHook = 0 then
    begin
      ShowMessage('键盘钩子安装失败，无法录制键盘输入');
      // 键盘钩子失败仍继续鼠标录制
    end;
  end;
  FillChar(GKeyDownState, SizeOf(GKeyDownState), 0);
  FLeftDown := False;
  FDownPendingIdx := -1;
  FDragging := False;
  if not FChkOpsAppend.Checked then
    FOps := nil; // 不追加时重新开始录制；勾选“追加录制”则在现有步骤后继续追加
  FOpsLastTick := 0;
  FOpsPendingValid := False;
  FOpsPendingTick := 0;
  RefreshOpsList;
  FOpsRecording := True;
  FBtnOpsRec.Caption := '■ 停止录制操作';
  if FChkOpsAppend.Checked then
    Log('追加录制中：在原有序列表后继续记录操作；回到本窗口点“停止录制操作”结束')
  else
    Log('操作录制中：在其他窗口进行单击/双击/右键/拖拽/键盘输入；回到本窗口点“停止录制操作”结束（本窗口内操作不记录）');
end;

procedure TMainForm.StopOpsRecording;
begin
  FOpsRecording := False;
  FOpsPendingValid := False; // 未完成的单击保持为单击
  FLeftDown := False;
  FDragging := False;
  FDownPendingIdx := -1;
  if GKeyHook <> 0 then
  begin
    UnhookWindowsHookEx(GKeyHook);
    GKeyHook := 0;
  end;
  if (not FRecording) and (GMouseHook <> 0) then
  begin
    UnhookWindowsHookEx(GMouseHook);
    GMouseHook := 0;
  end;
  FBtnOpsRec.Caption := '● 录制操作';
  Log(Format('操作录制结束，共记录 %d 个操作', [Length(FOps)]));
end;

procedure TMainForm.BtnOpsRecClick(Sender: TObject);
begin
  if FOpsRecording then
    StopOpsRecording
  else
    StartOpsRecording;
end;

procedure TMainForm.BtnOpsUndoClick(Sender: TObject);
begin
  if Length(FOps) > 0 then
  begin
    SetLength(FOps, Length(FOps) - 1);
    FOpsPendingValid := False;
    RefreshOpsList;
    Log('已撤销最后一个操作');
  end;
end;

procedure TMainForm.BtnOpsClearClick(Sender: TObject);
begin
  SetLength(FOps, 0);
  FOpsPendingValid := False;
  FOpsLastTick := 0;
  RefreshOpsList;
  Log('已清空操作序列');
end;

procedure TMainForm.StartOps(const Ops: TMouseOpArray; ATaskIdx: Integer);
begin
  if Length(Ops) = 0 then Exit;
  FActiveOps := Copy(Ops, 0, Length(Ops));
  FActiveOpsTaskIdx := ATaskIdx;
  FActiveOpsRunning := True;
  if (ATaskIdx >= 0) and (ATaskIdx < FListView.Items.Count) then
  begin
    FListView.Items[ATaskIdx].ImageIndex := -1;
    FListView.Items[ATaskIdx].SubItems[3] := Format('执行中 1/%d', [Length(FActiveOps)]);
  end;
  DoOpClick(FActiveOps[0]);
  if Length(FActiveOps) <= 1 then
  begin
    if (ATaskIdx >= 0) and (ATaskIdx < FListView.Items.Count) then
      FListView.Items[ATaskIdx].SubItems[3] :=
        Format('已点击 %s (%d步)', [FormatDateTime('hh:nn:ss', Now), Length(FActiveOps)]);
    Log(Format('操作序列执行完成，共 %d 步', [Length(FActiveOps)]));
    FActiveOpsRunning := False;
    FActiveOpsTaskIdx := -1;
  end
  else
  begin
    FActiveOpsIdx := 1;
    FActiveOpsDue := Now + FActiveOps[1].DelayMs / MSecsPerDay;
  end;
end;

procedure TMainForm.MouseAbsMove(X, Y: Integer);
var
  VX, VY, VW, VH: Integer;
  NX, NY: Integer;
begin
  VX := GetSystemMetrics(SM_XVIRTUALSCREEN);
  VY := GetSystemMetrics(SM_YVIRTUALSCREEN);
  VW := GetSystemMetrics(SM_CXVIRTUALSCREEN);
  VH := GetSystemMetrics(SM_CYVIRTUALSCREEN);
  if VW < 2 then VW := 2;
  if VH < 2 then VH := 2;
  NX := ((X - VX) * 65535) div (VW - 1);
  NY := ((Y - VY) * 65535) div (VH - 1);
  mouse_event(MOUSEEVENTF_MOVE or MOUSEEVENTF_ABSOLUTE or MOUSEEVENTF_VIRTUALDESK,
    NX, NY, 0, 0);
end;

procedure TMainForm.DoKeyClick(VK, Mods: Integer);
var
  Scan: DWORD;
  Flags: DWORD;

  function IsExtKey(AVK: Integer): Boolean;
  begin
    case AVK of
      VK_PRIOR, VK_NEXT, VK_END, VK_HOME, VK_LEFT, VK_UP, VK_RIGHT, VK_DOWN,
      VK_INSERT, VK_DELETE, VK_DIVIDE, VK_NUMLOCK, VK_RCONTROL, VK_RMENU,
      VK_LWIN, VK_RWIN, VK_APPS, VK_SNAPSHOT:
        Result := True;
    else
      Result := False;
    end;
  end;

begin
  Scan := MapVirtualKey(VK, 0);
  Flags := 0;
  if IsExtKey(VK) then Flags := KEYEVENTF_EXTENDEDKEY;
  if (Mods and MOD_WIN) <> 0 then keybd_event(VK_LWIN, 0, 0, 0);
  if (Mods and MOD_ALT) <> 0 then keybd_event(VK_MENU, 0, 0, 0);
  if (Mods and MOD_CTRL) <> 0 then keybd_event(VK_CONTROL, 0, 0, 0);
  if (Mods and MOD_SHIFT) <> 0 then keybd_event(VK_SHIFT, 0, 0, 0);
  if (Mods and (MOD_CTRL or MOD_ALT or MOD_WIN)) <> 0 then Sleep(30);
  keybd_event(VK, Scan, Flags, 0);
  Sleep(30);
  keybd_event(VK, Scan, Flags or KEYEVENTF_KEYUP, 0);
  Sleep(30);
  if (Mods and MOD_SHIFT) <> 0 then keybd_event(VK_SHIFT, 0, KEYEVENTF_KEYUP, 0);
  if (Mods and MOD_CTRL) <> 0 then keybd_event(VK_CONTROL, 0, KEYEVENTF_KEYUP, 0);
  if (Mods and MOD_ALT) <> 0 then keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, 0);
  if (Mods and MOD_WIN) <> 0 then keybd_event(VK_LWIN, 0, KEYEVENTF_KEYUP, 0);
end;

procedure TMainForm.DoOpClick(const Op: TMouseOp);
var
  Old, Cur: TPoint;
  Restore: Boolean;
  Steps, I: Integer;
begin
  if Op.Kind = opKey then
  begin
    DoKeyClick(Op.X, Op.Y);
    Sleep(150);
    Exit;
  end;
  Restore := FChkRestore.Checked;
  if Restore then GetCursorPos(Old);
  SetCursorPos(Op.X, Op.Y);
  Sleep(50);
  GetCursorPos(Cur);
  if (Cur.X <> Op.X) or (Cur.Y <> Op.Y) then
  begin
    SetCursorPos(Op.X, Op.Y);
    Sleep(50);
  end;
  case Op.Kind of
    opDouble:
      begin
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0);
        Sleep(30);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0);
        Sleep(80);
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0);
        Sleep(30);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0);
      end;
    opRight:
      begin
        mouse_event(MOUSEEVENTF_RIGHTDOWN, 0, 0, 0, 0);
        Sleep(40);
        mouse_event(MOUSEEVENTF_RIGHTUP, 0, 0, 0, 0);
      end;
    opDrag:
      begin
        Steps := Op.DurationMs div 25;
        if Steps < 4 then Steps := 4;
        if Steps > 120 then Steps := 120;
        mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0);
        for I := 1 to Steps do
        begin
          Sleep(Op.DurationMs div Steps);
          MouseAbsMove(Op.X + (Op.EndX - Op.X) * I div Steps,
            Op.Y + (Op.EndY - Op.Y) * I div Steps);
        end;
        MouseAbsMove(Op.EndX, Op.EndY);
        SetCursorPos(Op.EndX, Op.EndY);
        Sleep(20);
        mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0);
      end;
  else
    begin
      mouse_event(MOUSEEVENTF_LEFTDOWN, 0, 0, 0, 0);
      Sleep(40);
      mouse_event(MOUSEEVENTF_LEFTUP, 0, 0, 0, 0);
    end;
  end;
  Sleep(150);
  if Restore then SetCursorPos(Old.X, Old.Y);
end;

procedure TMainForm.BtnOpsRunNowClick(Sender: TObject);
begin
  if Length(FOps) = 0 then
  begin
    ShowMessage('还没有录制任何操作：请先点“录制操作”，或在任务列表中点击已保存的操作序列任务');
    Exit;
  end;
  Log(Format('立即执行操作序列：%d 步', [Length(FOps)]));
  StartOps(FOps, -1);
end;

procedure TMainForm.BtnOpsSaveTaskClick(Sender: TObject);
var
  T: TDateTime;
  I: Integer;
begin
  if Length(FOps) = 0 then
  begin
    ShowMessage('还没有录制任何操作，无法保存任务');
    Exit;
  end;
  if not ParseTimeStr(FEdTime.Text, T) then
  begin
    ShowMessage('时间格式不正确，请输入如 09:30 或 09:30:15（24 小时制）');
    FEdTime.SetFocus;
    Exit;
  end;
  SetLength(FTasks, Length(FTasks) + 1);
  for I := High(FTasks) downto 1 do
    FTasks[I] := FTasks[I - 1];
  FTasks[0].Time := T;
  FTasks[0].Note := Trim(FEdNote.Text);
  FTasks[0].LastFired := 0;
  FTasks[0].IsSeq := False;
  FTasks[0].IntervalMs := 0;
  FTasks[0].Points := nil;
  FTasks[0].IsOps := True;
  FTasks[0].Ops := Copy(FOps, 0, Length(FOps));
  FTasks[0].X := FOps[0].X;
  FTasks[0].Y := FOps[0].Y;
  SaveTasks;
  RefreshList;
  if not FArmed then SetArmed(True);
  if FListView.Items.Count > 0 then
    FListView.Items[0].Selected := True;
  Log(Format('已保存操作序列任务：%s %d 步 %s',
    [FormatDateTime('hh:nn:ss', T), Length(FOps), Trim(FEdNote.Text)]));
  FEdTime.SetFocus;
end;

procedure TMainForm.BtnOpsGenTimeClick(Sender: TObject);
begin
  FillTimeAuto;
  Log('已生成时间 ' + FEdTime.Text);
  FEdTime.SetFocus;
end;

procedure TMainForm.BtnAdvClick(Sender: TObject);
begin
  FAdvVisible := not FAdvVisible;
  FBtnTest.Visible := FAdvVisible;
  FBtnPick.Visible := FAdvVisible;
  FChkRestore.Visible := FAdvVisible;
  FPageControl.Visible := FAdvVisible;
  if FAdvVisible then
  begin
    ClientHeight := 674;
    FBtnAdv.Caption := '收起高级操作 ▲';
  end
  else
  begin
    ClientHeight := 404;
    FBtnAdv.Caption := '高级操作 ▼';
  end;
end;

procedure TMainForm.RefreshOpsCombo(SelectIdx: Integer = -1);
var
  I: Integer;
begin
  FSuppressOpsCombo := True;
  try
    FComboOps.Items.BeginUpdate;
    try
      FComboOps.Items.Clear;
      for I := 0 to High(FOpsLib) do
        FComboOps.Items.Add(Format('%s（%d步）', [FOpsLib[I].Name, Length(FOpsLib[I].Ops)]));
    finally
      FComboOps.Items.EndUpdate;
    end;
    if (SelectIdx >= 0) and (SelectIdx < FComboOps.Items.Count) then
      FComboOps.ItemIndex := SelectIdx
    else
      FComboOps.ItemIndex := -1;
  finally
    FSuppressOpsCombo := False;
  end;
end;

procedure TMainForm.ComboOpsChange(Sender: TObject);
var
  Idx: Integer;
begin
  if FSuppressOpsCombo then Exit;
  Idx := FComboOps.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FOpsLib)) then Exit;
  FOps := Copy(FOpsLib[Idx].Ops, 0, Length(FOpsLib[Idx].Ops));
  RefreshOpsList;
  Log(Format('已载入动作配置“%s”：%d 步（可“立即执行”、修改后“更新动作”或“保存为定时任务”）',
    [FOpsLib[Idx].Name, Length(FOps)]));
end;

procedure TMainForm.BtnOpsSaveLibClick(Sender: TObject);
var
  I, N, Tries: Integer;
  Name: string;
  Exists: Boolean;
begin
  if Length(FOps) = 0 then
  begin
    ShowMessage('还没有可保存的操作：请先录制操作，或在“已存动作”中选择');
    Exit;
  end;
  N := Length(FOpsLib) + 1;
  Tries := 0;
  repeat
    Name := Format('动作%d', [N]);
    Exists := False;
    for I := 0 to High(FOpsLib) do
      if FOpsLib[I].Name = Name then
      begin
        Exists := True;
        Break;
      end;
    if Exists then Inc(N);
    Inc(Tries);
  until (not Exists) or (Tries > 10000);
  SetLength(FOpsLib, Length(FOpsLib) + 1);
  FOpsLib[High(FOpsLib)].Name := Name;
  FOpsLib[High(FOpsLib)].Ops := Copy(FOps, 0, Length(FOps));
  SaveOpsLib;
  RefreshOpsCombo(High(FOpsLib));
  Log(Format('已保存动作配置“%s”：%d 步', [Name, Length(FOps)]));
end;

procedure TMainForm.BtnOpsUpdateLibClick(Sender: TObject);
var
  Idx: Integer;
begin
  Idx := FComboOps.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FOpsLib)) then
  begin
    ShowMessage('请先在“已存动作”下拉框中选中要更新的配置');
    Exit;
  end;
  if Length(FOps) = 0 then
  begin
    ShowMessage('当前列表没有操作步骤，无法更新');
    Exit;
  end;
  FOpsLib[Idx].Ops := Copy(FOps, 0, Length(FOps));
  SaveOpsLib;
  RefreshOpsCombo(Idx);
  Log(Format('已更新动作配置“%s”：%d 步', [FOpsLib[Idx].Name, Length(FOps)]));
end;

procedure TMainForm.BtnOpsDelLibClick(Sender: TObject);
var
  Idx, I: Integer;
begin
  Idx := FComboOps.ItemIndex;
  if (Idx < 0) or (Idx >= Length(FOpsLib)) then
  begin
    ShowMessage('请先在“已存动作”下拉框中选中要删除的配置');
    Exit;
  end;
  for I := Idx to High(FOpsLib) - 1 do
    FOpsLib[I] := FOpsLib[I + 1];
  SetLength(FOpsLib, Length(FOpsLib) - 1);
  SaveOpsLib;
  RefreshOpsCombo(-1);
  Log('已删除动作配置');
end;

procedure TMainForm.LoadOpsLib;
var
  Ini: TIniFile;
  Cnt, I: Integer;
  OpsArr: TMouseOpArray;
begin
  SetLength(FOpsLib, 0);
  if not FileExists(IniFileName) then Exit;
  Ini := TIniFile.Create(IniFileName);
  try
    Cnt := Ini.ReadInteger('General', 'OpsLibCount', 0);
    for I := 0 to Cnt - 1 do
    begin
      StrToOps(Ini.ReadString('OpsLib' + IntToStr(I), 'OpsData', ''), OpsArr);
      if Length(OpsArr) = 0 then Continue;
      SetLength(FOpsLib, Length(FOpsLib) + 1);
      FOpsLib[High(FOpsLib)].Name := Ini.ReadString('OpsLib' + IntToStr(I), 'Name', '动作' + IntToStr(I + 1));
      FOpsLib[High(FOpsLib)].Ops := OpsArr;
    end;
  finally
    Ini.Free;
  end;
end;

procedure TMainForm.SaveOpsLib;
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
          if Copy(Sections[I], 1, 6) = 'OpsLib' then
            Ini.EraseSection(Sections[I]);
      finally
        Sections.Free;
      end;
      Ini.WriteInteger('General', 'OpsLibCount', Length(FOpsLib));
      for I := 0 to High(FOpsLib) do
      begin
        Ini.WriteString('OpsLib' + IntToStr(I), 'Name', FOpsLib[I].Name);
        Ini.WriteString('OpsLib' + IntToStr(I), 'OpsData', OpsToStr(FOpsLib[I].Ops));
      end;
    finally
      Ini.Free;
    end;
  except
    // INI 保存失败时不影响使用
  end;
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
  FTasks[0].IsSeq := False;
  FTasks[0].IntervalMs := 0;
  FTasks[0].Points := nil;
  FTasks[0].IsOps := False;
  FTasks[0].Ops := nil;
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
    if FTasks[Idx].IsSeq then
    begin
      FSeqPoints := Copy(FTasks[Idx].Points, 0, Length(FTasks[Idx].Points));
      RefreshPointsList;
      FEdInterval.Text := IntToStr(FTasks[Idx].IntervalMs);
      FPageControl.ActivePage := FTabSeq;
      Log(Format('已载入序列点位：%d 个点，间隔 %d ms（可修改后“立即执行序列”或“保存为定时任务”）',
        [Length(FSeqPoints), FTasks[Idx].IntervalMs]));
    end
    else if FTasks[Idx].IsOps then
    begin
      FOps := Copy(FTasks[Idx].Ops, 0, Length(FTasks[Idx].Ops));
      RefreshOpsList;
      FPageControl.ActivePage := FTabOps;
      Log(Format('已载入操作序列：%d 步（可“立即执行”或修改后“保存为定时任务”）',
        [Length(FOps)]));
    end;
  end;
end;

procedure TMainForm.FillTimeAuto;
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
end;

procedure TMainForm.TimeLabelClick(Sender: TObject);
begin
  FillTimeAuto;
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
      if FTasks[I].IsOps then
      begin
        It.SubItems.Add('操作');
        It.SubItems.Add(Format('%d步', [Length(FTasks[I].Ops)]));
        It.SubItems.Add(FTasks[I].Note);
      end
      else if FTasks[I].IsSeq then
      begin
        It.SubItems.Add('序列');
        It.SubItems.Add(Format('%d点', [Length(FTasks[I].Points)]));
        It.SubItems.Add(Format('%s [间隔%dms]', [FTasks[I].Note, FTasks[I].IntervalMs]));
      end
      else
      begin
        It.SubItems.Add(IntToStr(FTasks[I].X));
        It.SubItems.Add(IntToStr(FTasks[I].Y));
        It.SubItems.Add(FTasks[I].Note);
      end;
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
  P: TPoint;
begin
  UpdateClock;

  if FPickWaiting and (Now >= FPickDue) then
  begin
    CancelPick;
    CapturePos;
  end;

  if FAppendWaiting and (Now >= FAppendDue) then
  begin
    FAppendWaiting := False;
    FBtnAppend.Caption := '追加坐标 (F7)';
    AddSeqPointAtCursor;
  end;

  // 正在执行的连续点击序列：到间隔时间就点击下一个点（无论定时/手动立即执行）
  if FActiveSeqRunning and (Now >= FActiveSeqDue) then
  begin
    if FActiveSeqIdx < Length(FActiveSeq) then
    begin
      P := FActiveSeq[FActiveSeqIdx];
      DoClick(P.X, P.Y);
      Inc(FActiveSeqIdx);
      if FActiveSeqIdx >= Length(FActiveSeq) then
      begin
        if (FActiveSeqTaskIdx >= 0) and (FActiveSeqTaskIdx < FListView.Items.Count) then
          FListView.Items[FActiveSeqTaskIdx].SubItems[3] :=
            Format('已点击 %s (%d点)', [FormatDateTime('hh:nn:ss', Now), Length(FActiveSeq)]);
        Log(Format('序列执行完成，共 %d 个点', [Length(FActiveSeq)]));
        FActiveSeqRunning := False;
        FActiveSeqTaskIdx := -1;
        SaveTasks;
      end
      else
        FActiveSeqDue := Now + FActiveSeqInterval / MSecsPerDay;
    end
    else
    begin
      FActiveSeqRunning := False;
      FActiveSeqTaskIdx := -1;
    end;
  end;

  // 正在执行的动作序列（单击/双击/右键 + 记录的时间差）
  if FActiveOpsRunning and (Now >= FActiveOpsDue) then
  begin
    if FActiveOpsIdx < Length(FActiveOps) then
    begin
      DoOpClick(FActiveOps[FActiveOpsIdx]);
      Inc(FActiveOpsIdx);
      if FActiveOpsIdx >= Length(FActiveOps) then
      begin
        if (FActiveOpsTaskIdx >= 0) and (FActiveOpsTaskIdx < FListView.Items.Count) then
          FListView.Items[FActiveOpsTaskIdx].SubItems[3] :=
            Format('已点击 %s (%d步)', [FormatDateTime('hh:nn:ss', Now), Length(FActiveOps)]);
        Log(Format('操作序列执行完成，共 %d 步', [Length(FActiveOps)]));
        FActiveOpsRunning := False;
        FActiveOpsTaskIdx := -1;
        SaveTasks;
      end
      else
        FActiveOpsDue := FActiveOpsDue + FActiveOps[FActiveOpsIdx].DelayMs / MSecsPerDay;
    end
    else
    begin
      FActiveOpsRunning := False;
      FActiveOpsTaskIdx := -1;
    end;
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
      if FTasks[I].IsOps and (Length(FTasks[I].Ops) > 0) then
      begin
        Log(Format('开始执行操作序列任务：%s 共 %d 步 %s',
          [FormatDateTime('hh:nn:ss', FTasks[I].Time), Length(FTasks[I].Ops), FTasks[I].Note]));
        StartOps(FTasks[I].Ops, I);
      end
      else if FTasks[I].IsSeq and (Length(FTasks[I].Points) > 0) then
      begin
        // 序列任务：从第一个点开始按间隔依次点击
        Log(Format('开始执行序列任务：%s 共 %d 个点，间隔 %d ms %s',
          [FormatDateTime('hh:nn:ss', FTasks[I].Time), Length(FTasks[I].Points),
           FTasks[I].IntervalMs, FTasks[I].Note]));
        StartSequence(FTasks[I].Points, FTasks[I].IntervalMs, I);
      end
      else
      begin
        DoClick(FTasks[I].X, FTasks[I].Y);
        if I < FListView.Items.Count then
        begin
          FListView.Items[I].ImageIndex := -1; // 已执行，去掉红色小钟
          FListView.Items[I].SubItems[3] := '已点击 ' + FormatDateTime('hh:nn:ss', NowTime);
        end;
        Log(Format('已执行任务：%s 点击 (%d, %d) %s',
          [FormatDateTime('hh:nn:ss', FTasks[I].Time), FTasks[I].X, FTasks[I].Y, FTasks[I].Note]));
      end;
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
  else if Msg.WParam = HOTKEY_ADD then
    BtnAddClick(nil)
  else if Msg.WParam = HOTKEY_APPEND then
    AddSeqPointAtCursor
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
  Cnt, I, X, Y, Interval: Integer;
  T: TDateTime;
  TS, S: string;
  LF: TDate;
  IsSeq, IsOps: Boolean;
  Pts: TPointArray;
  OpsArr: TMouseOpArray;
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
      IsSeq := Ini.ReadInteger('Task' + IntToStr(I), 'Seq', 0) <> 0;
      IsOps := Ini.ReadInteger('Task' + IntToStr(I), 'Ops', 0) <> 0;
      Interval := Ini.ReadInteger('Task' + IntToStr(I), 'Interval', 500);
      StrToPoints(Ini.ReadString('Task' + IntToStr(I), 'Points', ''), Pts);
      StrToOps(Ini.ReadString('Task' + IntToStr(I), 'OpsData', ''), OpsArr);
      if ParseTimeStr(TS, T) then
      begin
        SetLength(FTasks, Length(FTasks) + 1);
        FTasks[High(FTasks)].Time := T;
        FTasks[High(FTasks)].Note := S;
        IsoToDate(Ini.ReadString('Task' + IntToStr(I), 'LastFired', ''), LF);
        FTasks[High(FTasks)].LastFired := LF;
        if IsOps and (Length(OpsArr) > 0) then
        begin
          FTasks[High(FTasks)].IsSeq := False;
          FTasks[High(FTasks)].IntervalMs := 0;
          FTasks[High(FTasks)].Points := nil;
          FTasks[High(FTasks)].IsOps := True;
          FTasks[High(FTasks)].Ops := OpsArr;
          FTasks[High(FTasks)].X := OpsArr[0].X;
          FTasks[High(FTasks)].Y := OpsArr[0].Y;
        end
        else if IsSeq and (Length(Pts) > 0) then
        begin
          FTasks[High(FTasks)].IsSeq := True;
          FTasks[High(FTasks)].IntervalMs := Interval;
          FTasks[High(FTasks)].Points := Pts;
          FTasks[High(FTasks)].X := Pts[0].X;
          FTasks[High(FTasks)].Y := Pts[0].Y;
          FTasks[High(FTasks)].IsOps := False;
          FTasks[High(FTasks)].Ops := nil;
        end
        else
        begin
          FTasks[High(FTasks)].IsSeq := False;
          FTasks[High(FTasks)].IntervalMs := 0;
          FTasks[High(FTasks)].Points := nil;
          FTasks[High(FTasks)].IsOps := False;
          FTasks[High(FTasks)].Ops := nil;
          FTasks[High(FTasks)].X := X;
          FTasks[High(FTasks)].Y := Y;
        end;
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
        if FTasks[I].IsSeq then
        begin
          Ini.WriteInteger('Task' + IntToStr(I), 'Seq', 1);
          Ini.WriteInteger('Task' + IntToStr(I), 'Interval', FTasks[I].IntervalMs);
          Ini.WriteString('Task' + IntToStr(I), 'Points', PointsToStr(FTasks[I].Points));
        end;
        if FTasks[I].IsOps then
        begin
          Ini.WriteInteger('Task' + IntToStr(I), 'Ops', 1);
          Ini.WriteString('Task' + IntToStr(I), 'OpsData', OpsToStr(FTasks[I].Ops));
        end;
      end;
    finally
      Ini.Free;
    end;
  except
    // INI 保存失败时不影响使用
  end;
end;

end.

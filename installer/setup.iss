; ============================================================================
;  Punto de Venta - Script de instalador (Inno Setup 6)
;
;  Compilar:   ISCC.exe installer\setup.iss
;  Salida:     installer\output\PuntoDeVenta-Setup-<version>.exe
;
;  El instalador SOLO copia archivos. NO crea la base de datos: de eso se
;  encarga la aplicacion la primera vez que se abre (en %APPDATA%).
; ============================================================================

; ---------------------------------------------------------------------------
;  VARIABLES DE MARCA
;  Edita estos valores para cambiar la marca sin tocar el resto del script.
;  Tambien se pueden sobrescribir desde la linea de comandos, por ejemplo:
;      ISCC /DMyAppVersion=1.2.3 installer\setup.iss
; ---------------------------------------------------------------------------
#ifndef MyAppName
  #define MyAppName      "Punto de Venta"
#endif
#ifndef MyAppVersion
  #define MyAppVersion   "1.0.0"
#endif
#ifndef MyAppPublisher
  #define MyAppPublisher "com.puntoventa"
#endif
#ifndef MyAppExeName
  #define MyAppExeName   "PuntoDeVenta.exe"
#endif
#ifndef MyAppId
  ; GUID FIJO. NO CAMBIAR entre versiones: es lo que permite que una
  ; actualizacion se instale ENCIMA de la version anterior (misma AppId).
  #define MyAppId        "{{6A0B15F2-5D37-47A3-A82F-5EBEC47593C2}"
#endif

; Carpeta del build de release de Flutter (relativa a este .iss).
#define ReleaseDir      "..\build\windows\x64\runner\Release"
; Carpeta de datos del usuario, dentro de %APPDATA% (Roaming).
#define AppDataSubFolder "com.puntoventa\punto_venta"

[Setup]
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
DefaultDirName={autopf}\{#MyAppName}
DefaultGroupName={#MyAppName}
DisableProgramGroupPage=yes
UninstallDisplayIcon={app}\{#MyAppExeName}
UninstallDisplayName={#MyAppName}
OutputDir=output
OutputBaseFilename=PuntoDeVenta-Setup-{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; Instalacion para todos los usuarios (Program Files): requiere administrador.
PrivilegesRequired=admin
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
MinVersion=10.0
; Cierra la aplicacion si esta en ejecucion (instalacion o actualizacion).
CloseApplications=yes
CloseApplicationsFilter=*.exe
RestartApplications=no
SetupLogging=yes

[Languages]
Name: "spanish"; MessagesFile: "compiler:Languages\Spanish.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: checkedonce

[Files]
Source: "{#ReleaseDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

[Code]
var
  DeleteUserData: Boolean;

{ --------------------------------------------------------------------------
  Desinstalacion: pregunta al usuario con una casilla (DESMARCADA por
  defecto) si quiere borrar tambien sus datos. Si la marca, pide una segunda
  confirmacion advirtiendo que no se puede deshacer.
  En modo silencioso (/SILENT, /VERYSILENT) NUNCA se borran datos.
  -------------------------------------------------------------------------- }
function InitializeUninstall(): Boolean;
var
  DataForm: TSetupForm;
  InfoLabel: TNewStaticText;
  DataCheckBox: TNewCheckBox;
  OkButton: TNewButton;
begin
  DeleteUserData := False;
  Result := True;

  { Modo silencioso: no preguntar y jamas borrar. }
  if UninstallSilent then
    Exit;

  DataForm := CreateCustomForm(ScaleX(460), ScaleY(180), False, True);
  try
    DataForm.Caption := 'Desinstalar {#MyAppName}';

    InfoLabel := TNewStaticText.Create(DataForm);
    with InfoLabel do
    begin
      Parent := DataForm;
      Left := ScaleX(12);
      Top := ScaleY(12);
      Width := ScaleX(436);
      Height := ScaleY(56);
      WordWrap := True;
      Caption := 'Sus ventas, productos, respaldos y configuracion se guardan en su ' +
                 'perfil de usuario y NO se eliminaran al desinstalar.';
    end;

    DataCheckBox := TNewCheckBox.Create(DataForm);
    with DataCheckBox do
    begin
      Parent := DataForm;
      Left := ScaleX(12);
      Top := ScaleY(78);
      Width := ScaleX(436);
      Height := ScaleY(22);
      Caption := 'Borrar tambien mis ventas, productos y respaldos';
      Checked := False;   { DESMARCADA por defecto. }
    end;

    OkButton := TNewButton.Create(DataForm);
    with OkButton do
    begin
      Parent := DataForm;
      Caption := 'Desinstalar';
      Left := ScaleX(363);
      Top := ScaleY(142);
      Width := ScaleX(85);
      Height := ScaleY(25);
      ModalResult := mrOk;
      Default := True;
    end;

    DataForm.ActiveControl := OkButton;
    DataForm.ShowModal();

    if DataCheckBox.Checked then
    begin
      if MsgBox('ATENCION: esta a punto de BORRAR DEFINITIVAMENTE todas sus ' +
                'ventas, productos y respaldos.' + #13#10 + #13#10 +
                'Esta accion NO se puede deshacer.' + #13#10 + #13#10 +
                'Confirma que desea borrar los datos?',
                mbConfirmation, MB_YESNO or MB_DEFBUTTON2) = IDYES then
        DeleteUserData := True
      else
        DeleteUserData := False;
    end;
  finally
    DataForm.Free();
  end;
end;

procedure CurUninstallStepChanged(CurUninstallStep: TUninstallStep);
var
  DataDir: String;
begin
  if (CurUninstallStep = usPostUninstall) and DeleteUserData then
  begin
    DataDir := ExpandConstant('{userappdata}\{#AppDataSubFolder}');
    if DirExists(DataDir) then
      DelTree(DataDir, True, True, True);
  end;
end;

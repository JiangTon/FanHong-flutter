; ============================================================
; 番红 · Windows 安装包脚本（Inno Setup 6，Unicode 版）
; ------------------------------------------------------------
; 使用步骤：
;   1) 项目根目录执行：flutter build windows --release
;   2) 用 Inno Setup 6 打开本脚本，点「编译」；或命令行：
;      "C:\Program Files (x86)\Inno Setup 6\ISCC.exe" FanHong.iss
;   3) 产物在 installer\Output\番红_Setup_2.0.0.exe
; ------------------------------------------------------------
; 若编译报缺 ChineseSimplified.isl：
;   到 https://jrsoftware.org/ishelp/index.php?topic=translations
;   下载简体中文语言包，放到 Inno Setup 安装目录的 Languages 文件夹。
;   或删掉下面 [Languages] 里的 chinese 那行，先用英文界面。
; ============================================================

#define MyAppName      "番红"
#define MyAppExeName   "fanhong.exe"
#define MyAppVersion   "2.2.0"
#define MyAppPublisher "com.fanqie"
#define MyAppURL       "https://github.com/"
#define MyAppId        "{{8F3C2A1D-5E7B-4A9C-B2D1-6F8E0A3C7B45}}"

[Setup]
; 升级安装时靠 AppId 识别同一个程序，不要随意改
AppId={#MyAppId}
AppName={#MyAppName}
AppVersion={#MyAppVersion}
AppVerName={#MyAppName} {#MyAppVersion}
AppPublisher={#MyAppPublisher}
AppPublisherURL={#MyAppURL}
AppSupportURL={#MyAppURL}
; 安装目录用英文，避免中文路径在部分库/命令行下出问题；开始菜单文件夹保留中文
DefaultDirName={autopf}\FanHong
DefaultGroupName={#MyAppName}
AllowNoIcons=yes
OutputDir=Output
OutputBaseFilename=番红_Setup_{#MyAppVersion}
SetupIconFile=..\windows\runner\resources\app_icon.ico
UninstallDisplayIcon={app}\{#MyAppExeName}
Compression=lzma2/max
SolidCompression=yes
WizardStyle=modern
; 仅 64 位安装（Inno Setup 7 用 x64compatible，旧版用 x64）；
; 如需 32 位系统也能装，删掉这一行
ArchitecturesInstallIn64BitMode=x64compatible

[Languages]
Name: "chinese"; MessagesFile: "compiler:Languages\ChineseSimplified.isl"
Name: "english"; MessagesFile: "compiler:Default.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
; 把 Release 整个目录（含 data 子目录里的 app.so、flutter_assets）递归打进去
Source: "..\build\windows\x64\runner\Release\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs

[Icons]
Name: "{group}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"
Name: "{group}\{cm:UninstallProgram,{#MyAppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#MyAppName}"; Filename: "{app}\{#MyAppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#MyAppExeName}"; Description: "{cm:LaunchProgram,{#MyAppName}}"; Flags: nowait postinstall skipifsilent

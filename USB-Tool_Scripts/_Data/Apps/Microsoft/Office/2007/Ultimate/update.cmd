@echo off

title Updating Microsoft Office Ultimate 2007

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft no longer offers Office Ultimate 2007. Office 2007's support ended in
rem October 2017. install.cmd starts the setup.exe on the disc, or mounts an .iso / .img of it and starts the setup.exe
rem on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   en_office_ultimate_2007_dvd_x12-22244.iso (558557184 bytes): https://files.rg-adguard.net/file/ea149be7-cdeb-a5a5-6877-998680660953
rem   en_office_ultimate_2007_united_states_x86_dvd_480625.iso (579127296 bytes): https://files.rg-adguard.net/file/15870d84-6fd0-416c-f109-d352c2a929ec
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: en_office_ultimate_2007_united_states_x86_dvd_480625.iso
rem (served whole). Patches are applied with SmartVersion's smv.exe, and what's made is checked against the hashes
rem above. It's slow (one connection at a time, and one app at a time), and if it doesn't work, the app is left to be
rem saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_office_ultimate_2007_united_states_x86_dvd_480625.iso; or en_office_ultimate_2007_DVD_X12-22244.iso. Each is a
rem file whose SHA-1, size and MD5 in archive.org's own list match those files.rg-adguard.net lists, and it's checked
rem against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Office Ultimate 2007" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d" ^
    -Hash "33bfc8cd199001427769a9f7247952a47dab81a4649c516ebb0678aef52189ba,5952fd9bb667b032fc55e76cf0753ac520fe2a9a6a35e31b93b5d83e9b54b3d8" ^
    -RgAdguard "15870d84-6fd0-416c-f109-d352c2a929ec" ^
    -ArchiveOrg "https://archive.org/download/en_office_ultimate_2007_united_states_x86_dvd_480625/en_office_ultimate_2007_united_states_x86_dvd_480625.iso,https://archive.org/download/microsoftoffice2007unitedstates/Microsoft%%20Office%%202007%%20United%%20States/en_office_ultimate_2007_DVD_X12-22244.iso" ^
    -Note "Microsoft no longer offers Office Ultimate 2007. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there. It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/9136fbf0-64e1-c0e6-52a7-0c55baf4d42d."
call :result

if /i not "%~1" == "/nopause" pause
exit /b %result%

rem keeps the worst result: failed (1), then needs a manual update (2), then Defender blocked files (3), then OK (0)
:result
set "code=%errorlevel%"
set "rank=3"
if "%code%" == "0" set "rank=0"
if "%code%" == "3" set "rank=1"
if "%code%" == "2" set "rank=2"
if %rank% GTR %resultRank% (
	set "resultRank=%rank%"
	set "result=%code%"
	if %rank% == 3 set "result=1"
)
exit /b 0

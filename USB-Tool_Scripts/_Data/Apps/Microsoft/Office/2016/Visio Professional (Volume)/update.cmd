@echo off

title Updating Microsoft Visio Professional 2016 (Volume)

rem Updates this app with the shared helper _Data\Apps\_Update-App.ps1 (see that file for the options)
rem Run it on its own, or let Update-Tool.cmd run it for every app
rem Each kind of download has its own folder here: Installer (install.cmd), Portable (run.cmd), CLI (cli.cmd)

rem clear PSModulePath so Windows PowerShell loads its own modules (it breaks if started from PowerShell 7)
set "PSModulePath="
set "result=0"
set "resultRank=0"

rem Installer (saved by hand, once: Microsoft only offers Visio Professional 2016 (Volume) to volume licence customers,
rem not as a public download. Visio Professional 2016's support ended in October 2025. install.cmd starts the setup.exe
rem on the disc, or mounts an .iso / .img of it and starts the setup.exe on that)
rem -Hash: the SHA-256s files.rg-adguard.net lists for the English copies of it, so a disc image or installer saved here
rem must be one of these (a disc copied as files can't be checked):
rem   SW_DVD5_Visio_Pro_2016_64Bit_English_MLF_X20-42764.ISO (626372608 bytes): https://files.rg-adguard.net/file/ec6d39ca-f7e3-3ce2-b625-e385980a19f3
rem   SW_DVD5_Visio_Pro_2016_W32_English_MLF_X20-41585.ISO (521392128 bytes): https://files.rg-adguard.net/file/2924c37a-69e3-ab7d-d4a6-b35025cd4ffc
rem   en_visio_professional_2016_x86_x64_dvd_6962139.iso (2421987328 bytes): https://files.rg-adguard.net/file/3e412000-e7d9-3aa1-7e35-b99e0fdf3bb0
rem -RgAdguard: when nothing's been saved here, it's got from rg-adguard's free download: one of these, the first that
rem can be made from discs already on the USB, else the first: SW_DVD5_Visio_Pro_2016_W32_English_MLF_X20-41585.ISO
rem (served whole); or en_visio_professional_2016_x86_x64_dvd_6962139.iso (a patch of 2016 Professional Plus (Volume)'s
rem en_office_professional_plus_2016_x86_x64_dvd_6962141.iso: only the patch is downloaded when that's on the USB
rem already, else that disc too, just to make it). Patches are applied with SmartVersion's smv.exe, and what's made is
rem checked against the hashes above. It's slow (one connection at a time, and one app at a time), and if it doesn't
rem work, the app is left to be saved by hand.
rem -ArchiveOrg: when that doesn't work, it's got from the Internet Archive, the first of these that works:
rem en_visio_professional_2016_x86_x64_dvd_6962139.iso. Each is a file whose SHA-1, size and MD5 in archive.org's own
rem list match those files.rg-adguard.net lists, and it's checked against the SHA-256s above before it's kept.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\..\..\..\_Update-App.ps1" -AppDir "%~dp0Installer" ^
    -Name "Microsoft Visio Professional 2016 (Volume)" ^
    -Manual -NoUpdates -VersionFromImage ^
    -Page "https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7" ^
    -Hash "974159acb406996d2c64a116ff6ec65b000bdcaaefbecd236133945f25af3fdb,967b2a8de22d91376f0dab1debdab8dcf738efbc7982bd8012befb31809f2df9,c5e5afeca2ff307c661f6cae7d317ceb31c711bc824c2969cf385075073300ee" ^
    -RgAdguard "2924c37a-69e3-ab7d-d4a6-b35025cd4ffc,3e412000-e7d9-3aa1-7e35-b99e0fdf3bb0" ^
    -ArchiveOrg "https://archive.org/download/en_visio_professional_2016_x86_x64_dvd_6962139_202107/en_visio_professional_2016_x86_x64_dvd_6962139.iso" ^
    -Note "Microsoft only offers Visio Professional 2016 (Volume) to volume licence customers, not as a public download. Copy its disc into Installer\x86 (setup.exe and the folders next to it), or put an .iso of it there; a 64-bit disc goes in Installer\x64 instead (used first on 64-bit Windows). It's checked against the SHA-256s files.rg-adguard.net lists for the English copies of it (named in update.cmd), so it must be one of those. files.rg-adguard.net lists its copies, with their SHA-1 and SHA-256: https://files.rg-adguard.net/files/717f3a41-0751-e812-1705-1fda71b770d7."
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

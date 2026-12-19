# Windows x64, LLVM-MinGW and SCons. Run from PowerShell in a clean checkout.
param(
    [string]$BuildRoot = (Join-Path ([IO.Path]::GetTempPath()) "emberwatch-native"),
    [string]$Python = "python"
)
$ErrorActionPreference = 'Stop'
$revision = 'e83fd0904c13356ed1d4c3d09f8bb9132bdc6b77'
$cpp = Join-Path $BuildRoot 'godot-cpp'
$bin = Join-Path $PSScriptRoot 'bin'
$profile = Join-Path $PSScriptRoot 'profile.json'
Get-Command clang++.exe, git.exe -ErrorAction Stop | Out-Null
& $Python -m SCons --version
if ($LASTEXITCODE) { throw 'Install SCons in the selected Python environment.' }
if (-not (Test-Path -LiteralPath $cpp)) {
    & git.exe clone --depth 1 --branch godot-4.5-stable https://github.com/godotengine/godot-cpp.git $cpp
    if ($LASTEXITCODE) { throw 'Cannot fetch godot-cpp.' }
}
Push-Location -LiteralPath $cpp
try {
    if ((& git.exe rev-parse HEAD) -ne $revision) { throw 'Unexpected godot-cpp revision. Use an empty BuildRoot.' }
    # The LLVM-MinGW C++ headers do not include <cstdlib> transitively.
    # Patch only the temporary dependency and restore the file after the build.
    $source = Join-Path $cpp 'src\godot.cpp'
    $original = [IO.File]::ReadAllBytes($source)
    $needsInclude = -not (Select-String -LiteralPath $source -SimpleMatch '#include <cstdlib>' -Quiet)
    try {
        if ($needsInclude) {
            $header = [Text.Encoding]::ASCII.GetBytes("#include <cstdlib>" + [Environment]::NewLine)
            [IO.File]::WriteAllBytes($source, [byte[]]($header + $original))
        }
        & $Python -m SCons platform=windows arch=x86_64 target=template_release use_mingw=yes use_llvm=yes "build_profile=$profile" -j8
        if ($LASTEXITCODE) { throw 'godot-cpp compilation failed.' }
    } finally {
        if ($needsInclude) { [IO.File]::WriteAllBytes($source, $original) }
    }
} finally {
    Pop-Location
}
New-Item -ItemType Directory -Force -Path $bin | Out-Null
$library = Join-Path $cpp 'bin\libgodot-cpp.windows.template_release.x86_64.a'
$flags = @(
    '-std=c++17', '-fno-exceptions', '-O3', '-ffp-contract=off', '-DNDEBUG',
    '-DWINDOWS_ENABLED', '-DWIN32', '-D_WIN32_WINNT=0x0A00', '-static', '-shared',
    "-I$cpp\include", "-I$cpp\gen\include", "-I$cpp\gdextension",
    "$PSScriptRoot\horde.cpp", "$PSScriptRoot\windows.cpp", $library, '-o', "$bin\ember_horde.dll"
)
& clang++.exe @flags
if ($LASTEXITCODE) { throw 'ember_horde compilation failed. Close the game and editor before rebuilding.' }
Copy-Item -LiteralPath "$PSScriptRoot\ember_horde.gdextension.in" -Destination "$bin\ember_horde.gdextension"
Copy-Item -LiteralPath "$cpp\LICENSE.md" -Destination "$bin\godot-cpp-LICENSE.md"

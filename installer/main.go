// Installer and launcher for Claude Usage Tracker (Windows).
// One exe: run it to install; once installed, the same exe starts the widget or opens the pages.
// It only unpacks the (readable) scripts it contains and runs them hidden. Standard library only.
package main

import (
	"embed"
	"fmt"
	"io"
	"io/fs"
	"os"
	"os/exec"
	"path/filepath"
	"strings"
	"syscall"
	"unsafe"
)

//go:embed payload
var payload embed.FS

const (
	appName      = "Claude Usage Tracker"
	appVersion   = "1.1.0"
	exeName      = "ClaudeUsageTracker.exe"
	uninstallKey = `HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\ClaudeUsageTracker`

	createNoWindow     = 0x08000000
	createNewProcGroup = 0x00000200

	mbOK       = 0x0
	mbYesNo    = 0x4
	mbIconErr  = 0x10
	mbIconWarn = 0x30
	mbIconInfo = 0x40
	idYes      = 6
)

var msgBox = syscall.NewLazyDLL("user32.dll").NewProc("MessageBoxW")

func box(text string, flags uintptr) int {
	t, _ := syscall.UTF16PtrFromString(text)
	c, _ := syscall.UTF16PtrFromString(appName)
	r, _, _ := msgBox.Call(0, uintptr(unsafe.Pointer(t)), uintptr(unsafe.Pointer(c)), flags)
	return int(r)
}

func hidden(cmd *exec.Cmd, extra uint32) {
	cmd.SysProcAttr = &syscall.SysProcAttr{HideWindow: true, CreationFlags: createNoWindow | extra}
}

// run waits for the command and returns its combined output.
func run(name string, args ...string) (string, error) {
	cmd := exec.Command(name, args...)
	hidden(cmd, 0)
	out, err := cmd.CombinedOutput()
	return string(out), err
}

// start launches a command and does not wait for it.
func start(name string, args ...string) error {
	cmd := exec.Command(name, args...)
	hidden(cmd, createNewProcGroup)
	return cmd.Start()
}

func psFile(dir, script string, extra ...string) []string {
	return append([]string{"-NoProfile", "-ExecutionPolicy", "Bypass", "-File", filepath.Join(dir, script)}, extra...)
}

func exists(p string) bool { _, err := os.Stat(p); return err == nil }

func tail(s string, n int) string {
	s = strings.TrimSpace(s)
	if len(s) > n {
		return "..." + s[len(s)-n:]
	}
	return s
}

func lastError(dir string) string {
	b, err := os.ReadFile(filepath.Join(dir, "data", "errors.log"))
	if err != nil {
		return ""
	}
	lines := strings.Split(strings.TrimSpace(string(b)), "\n")
	return strings.TrimSpace(lines[len(lines)-1])
}

func haveClaude() bool {
	if _, err := exec.LookPath("claude"); err == nil {
		return true
	}
	return exists(filepath.Join(os.Getenv("USERPROFILE"), ".local", "bin", "claude.exe"))
}

func stopWidget() {
	run("powershell.exe", "-NoProfile", "-Command",
		`Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*widget.ps1*' } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }`)
}

func launchWidget(dir string) {
	start("powershell.exe", append([]string{"-STA"}, psFile(dir, "widget.ps1")...)...)
}

func openFile(p string) {
	start("rundll32.exe", "url.dll,FileProtocolHandler", p)
}

func extract(dir string) error {
	return fs.WalkDir(payload, "payload", func(p string, d fs.DirEntry, err error) error {
		if err != nil {
			return err
		}
		rel := strings.TrimPrefix(strings.TrimPrefix(p, "payload"), "/")
		if rel == "" {
			return nil
		}
		target := filepath.Join(dir, filepath.FromSlash(rel))
		if d.IsDir() {
			return os.MkdirAll(target, 0o755)
		}
		b, err := payload.ReadFile(p)
		if err != nil {
			return err
		}
		return os.WriteFile(target, b, 0o644)
	})
}

func copySelf(dst string) error {
	self, err := os.Executable()
	if err != nil {
		return err
	}
	if strings.EqualFold(self, dst) {
		return nil
	}
	in, err := os.Open(self)
	if err != nil {
		return err
	}
	defer in.Close()
	out, err := os.Create(dst)
	if err != nil {
		return err
	}
	defer out.Close()
	_, err = io.Copy(out, in)
	return err
}

func regAdd(name, kind, value string) {
	run("reg.exe", "add", uninstallKey, "/v", name, "/t", kind, "/d", value, "/f")
}

func install(dir string) {
	if !haveClaude() {
		if box("Claude Code was not found on this computer.\n\nThis tracker reads your usage through Claude Code. Install it and sign in first, then run this setup again.\n\nContinue anyway?", mbYesNo|mbIconWarn) != idYes {
			return
		}
	}
	if box(fmt.Sprintf("Install %s %s?\n\nFolder: %s\n\nIt saves a usage reading every 30 minutes, shows a small card on your desktop and starts with Windows. It sends nothing anywhere and never asks for your login. This takes about a minute.", appName, appVersion, dir), mbYesNo|mbIconInfo) != idYes {
		return
	}
	stopWidget()
	if err := os.MkdirAll(dir, 0o755); err != nil {
		box("Could not create the folder:\n"+err.Error(), mbIconErr)
		return
	}
	if err := extract(dir); err != nil {
		box("Could not unpack the files:\n"+err.Error(), mbIconErr)
		return
	}
	exe := filepath.Join(dir, exeName)
	if err := copySelf(exe); err != nil {
		box("Could not copy the program:\n"+err.Error(), mbIconErr)
		return
	}
	// 1) the recorder (takes the first reading; this is the step that needs Claude Code signed in)
	if out, err := run("powershell.exe", psFile(dir, "install.ps1")...); err != nil {
		msg := lastError(dir)
		if msg == "" {
			msg = tail(out, 400)
		}
		box("The recorder could not be set up. Is Claude Code installed and signed in to your plan?\n\n"+msg, mbIconErr)
		return
	}
	// 2) the desktop card, Start Menu entries, Apps & features entry
	if out, err := run("powershell.exe", psFile(dir, "install-widget.ps1")...); err != nil {
		box("The desktop card could not be set up:\n\n"+tail(out, 400), mbIconWarn)
	}
	run("powershell.exe", psFile(dir, "make-shortcuts.ps1", "-Exe", exe)...)
	run("powershell.exe", psFile(dir, "install-refresh.ps1")...) // dashboard buttons (Refresh stats, Import chats)
	regAdd("DisplayName", "REG_SZ", appName)
	regAdd("DisplayVersion", "REG_SZ", appVersion)
	regAdd("InstallLocation", "REG_SZ", dir)
	regAdd("DisplayIcon", "REG_SZ", filepath.Join(dir, "icon.ico"))
	regAdd("UninstallString", "REG_SZ", `"`+exe+`" --uninstall`)
	regAdd("NoModify", "REG_DWORD", "1")
	regAdd("NoRepair", "REG_DWORD", "1")
	// 3) token and activity counting reads your whole Claude Code history: let it run in the background
	start("powershell.exe", psFile(dir, "install-tokens.ps1")...)
	box("Done.\n\nThe usage card is at the top right of your screen (and as an orange dot near the clock). The dashboard opens in your browser.\n\nTokens and activity from your Claude Code history are being counted in the background and appear within a few minutes.\n\nStart Menu: \"Claude usage widget\" starts the card again, \"Uninstall Claude Usage Tracker\" removes everything.", mbIconInfo)
}

func uninstall(dir string) {
	if box("Remove "+appName+"?", mbYesNo|mbIconWarn) != idYes {
		return
	}
	keep := box("Keep your usage history (the data folder) in case you install again?", mbYesNo|mbIconInfo) == idYes
	stopWidget()
	for _, s := range []string{"uninstall.ps1", "uninstall-widget.ps1", "uninstall-tokens.ps1", "uninstall-refresh.ps1"} {
		run("powershell.exe", psFile(dir, s)...)
	}
	run("powershell.exe", "-NoProfile", "-Command",
		`Remove-Item -Recurse -Force -ErrorAction SilentlyContinue (Join-Path ([Environment]::GetFolderPath('Programs')) 'Claude Usage Tracker')`)
	run("reg.exe", "delete", uninstallKey, "/f")
	q := strings.ReplaceAll(dir, "'", "''")
	var cleanup string
	if keep {
		cleanup = fmt.Sprintf(`Start-Sleep 3; Get-ChildItem -LiteralPath '%s' -Force | Where-Object { $_.Name -ne 'data' } | Remove-Item -Recurse -Force -ErrorAction SilentlyContinue`, q)
	} else {
		cleanup = fmt.Sprintf(`Start-Sleep 3; Remove-Item -LiteralPath '%s' -Recurse -Force -ErrorAction SilentlyContinue`, q)
	}
	start("powershell.exe", "-NoProfile", "-Command", cleanup)
	box("Removed.", mbIconInfo)
}

func main() {
	self, err := os.Executable()
	if err != nil {
		box(err.Error(), mbIconErr)
		return
	}
	selfDir := filepath.Dir(self)
	installed := exists(filepath.Join(selfDir, "widget.ps1"))
	dir := filepath.Join(os.Getenv("LOCALAPPDATA"), appName)

	args := os.Args[1:]
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--dir":
			if i+1 < len(args) {
				dir = args[i+1]
				i++
			}
		case "--widget":
			launchWidget(selfDir)
			return
		case "--dashboard":
			openFile(filepath.Join(selfDir, "dashboard.html"))
			return
		case "--wrapped":
			openFile(filepath.Join(selfDir, "wrapped.html"))
			return
		case "--uninstall":
			uninstall(selfDir)
			return
		}
	}
	if installed && len(args) == 0 {
		launchWidget(selfDir) // double-clicked the installed program: just start the card
		return
	}
	install(dir)
}

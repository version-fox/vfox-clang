// Copyright 2026 vfox-clang contributors
//
// Licensed under the Apache License, Version 2.0 (the "License");
// you may not use this file except in compliance with the License.
// You may obtain a copy of the License at
//
//   http://www.apache.org/licenses/LICENSE-2.0
//
// Unless required by applicable law or agreed to in writing, software
// distributed under the License is distributed on an "AS IS" BASIS,
// WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
// See the License for the specific language governing permissions and
// limitations under the License.

package macos

import (
	"os"
	"os/exec"
	"path/filepath"
	"runtime"
	"strings"
	"testing"

	"github.com/version-fox/vfox-clang/tests/e2e/common"
)

// A successful install and even a compile-only test miss the linker error in #39.
func TestE2ELink(t *testing.T) {
	if testing.Short() || runtime.GOOS != "darwin" {
		t.Skip("requires macOS and a real clang install")
	}
	vfox := common.DownloadVfox(t, common.Platform(t))
	dir := t.TempDir()
	plugin := filepath.Join(dir, "clang.zip")
	if err := common.BuildPluginZip(filepath.Join("..", "..", ".."), plugin); err != nil {
		t.Fatal(err)
	}
	env := []string{
		"PATH=/usr/bin:/bin:/usr/sbin:/sbin",
		"HOME=" + dir,
		"TMPDIR=" + dir,
		"CI=1",
		"VFOX_HOME=" + filepath.Join(dir, ".vfox"),
		"PIXI_CACHE_DIR=" + filepath.Join(dir, "cache"),
	}
	if developer := os.Getenv("DEVELOPER_DIR"); developer != "" {
		env = append(env, "DEVELOPER_DIR="+developer)
	}
	run := func(t *testing.T, program string, args ...string) string {
		t.Helper()
		cmd := exec.Command(program, args...)
		cmd.Dir, cmd.Env = dir, env
		out, err := cmd.CombinedOutput()
		if err != nil {
			t.Fatalf("%s: %v\n%s", cmd, err, out)
		}
		return strings.TrimSpace(string(out))
	}
	run(t, vfox, "add", "--source", plugin, "clang")
	const source = `#include <stdio.h>
#ifdef __apple_build_version__
#error expected conda-forge clang
#endif
int main(void) { puts(__clang_version__); return 0; }
`
	const cxxSource = `#include <iostream>
#ifdef __apple_build_version__
#error expected conda-forge clang
#endif
int main() { std::cout << __clang_version__ << std::endl; }
`
	for name, text := range map[string]string{"main.c": source, "main.cpp": cxxSource} {
		if err := os.WriteFile(filepath.Join(dir, name), []byte(text), 0o600); err != nil {
			t.Fatal(err)
		}
	}
	// 18.1.1 needs SDK discovery and 19.1.0 does not bundle a usable linker.
	for _, version := range []string{"17.0.6", "18.1.1", "19.1.0"} {
		t.Run(version, func(t *testing.T) {
			run(t, vfox, "install", "clang@"+version, "-y")
			for compiler, file := range map[string]string{"clang": "main.c", "clang++": "main.cpp"} {
				probe := compiler + "-" + version
				run(t, vfox, "exec", "clang@"+version, "--", compiler, file, "-o", probe)
				got, _, _ := strings.Cut(run(t, filepath.Join(dir, probe)), " ")
				if got != version {
					t.Fatalf("program built with %s %q, want %q", compiler, got, version)
				}
			}
		})
	}
}

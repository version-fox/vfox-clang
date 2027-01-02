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

package common

import (
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"testing"
)

// Factory starts a fresh target for one scenario. It stops the target when the
// test ends.
type Factory func(t *testing.T) Target

// RunAll runs every scenario, each in a fresh target. The scenarios that change
// what GitHub answers use fake, which runs on the host.
func RunAll(t *testing.T, factory Factory, a *Artifacts, fake *FakeGitHub) {
	t.Run("search lists the versions, --no-cache included", func(t *testing.T) {
		scenarioSearch(t, NewSandbox(t, factory(t), a))
	})
	t.Run("HTTP failures name their cause", func(t *testing.T) {
		scenarioHTTPFailures(t, NewSandbox(t, factory(t), a), fake)
	})
	t.Run("a failed install leaves no lock or partial install", func(t *testing.T) {
		scenarioFailedInstall(t, NewSandbox(t, factory(t), a), fake)
	})
	t.Run("install with a space in HOME", func(t *testing.T) {
		scenarioInstall(t, NewSandbox(t, factory(t), a))
	})
	t.Run("a system clang is detected and linked", func(t *testing.T) {
		scenarioDetect(t, NewSandbox(t, factory(t), a))
	})
}

// requireFailure fails the test when a command exited with status 0.
func requireFailure(t *testing.T, result Result, what string) {
	t.Helper()
	if result.Code == 0 {
		t.Fatalf("%s: exit status 0, want a failure\n%s", what, result.Output)
	}
}

// requireNoOutput fails the test when the output has any of the parts.
func requireNoOutput(t *testing.T, result Result, what string, parts ...string) {
	t.Helper()
	for _, part := range parts {
		if strings.Contains(result.Output, part) {
			t.Fatalf("%s: output has %q\n%s", what, part, result.Output)
		}
	}
}

// requireHomeWithSpace guards the premise of the install scenarios: issue #5 only
// shows with a space in HOME.
func requireHomeWithSpace(t *testing.T, s *Sandbox) {
	t.Helper()
	if !strings.Contains(s.Home, " ") {
		t.Fatalf("HOME %q has no space; the scenario needs one", s.Home)
	}
}

// scenarioSearch lists the versions from the real manifest, then does the same
// with `-- --no-cache`, which vfox passes to the plugin only after the --.
func scenarioSearch(t *testing.T, s *Sandbox) {
	s.AddPlugin(t)

	first := s.VfoxRetry(t, nil, "search", "clang")
	requireStatus(t, first, 0, "vfox search clang")
	requireOutput(t, first, "vfox search clang", "Available versions:")
	if len(ParseVersions(first.Output)) == 0 {
		t.Fatalf("vfox search clang listed no version:\n%s", first.Output)
	}

	refreshed := s.VfoxRetry(t, nil, "search", "clang", "--", "--no-cache")
	requireStatus(t, refreshed, 0, "vfox search clang -- --no-cache")
	requireOutput(t, refreshed, "vfox search clang -- --no-cache", "Available versions:")
	if len(ParseVersions(refreshed.Output)) == 0 {
		t.Fatalf("vfox search clang -- --no-cache listed no version:\n%s", refreshed.Output)
	}
}

// scenarioHTTPFailures points the plugin at a mirror that answers wrongly, and
// checks that vfox reports what went wrong (issue #6). Errors are not cached, so
// one sandbox serves all three cases.
func scenarioHTTPFailures(t *testing.T, s *Sandbox, fake *FakeGitHub) {
	s.AddPlugin(t)
	mirror := map[string]string{"GITHUB_URL": fake.URL()}

	fake.SetManifest(404, "Not Found")
	notFound := s.Vfox(t, mirror, "search", "clang")
	requireFailure(t, notFound, "a 404 manifest")
	requireOutput(t, notFound, "a 404 manifest", "Failed to get versions: status 404")
	requireNoOutput(t, notFound, "a 404 manifest", "concatenate")

	fake.SetManifest(200, "<html>the manifest has no list</html>")
	noList := s.Vfox(t, mirror, "search", "clang")
	requireFailure(t, noList, "a manifest without a list")
	requireOutput(t, noList, "a manifest without a list", "the manifest has no version list")

	closed := map[string]string{"GITHUB_URL": "http://127.0.0.1:" + strconv.Itoa(ClosedPort(t))}
	unreachable := s.Vfox(t, closed, "search", "clang")
	requireFailure(t, unreachable, "an unreachable mirror")
	requireOutput(t, unreachable, "an unreachable mirror", "Failed to request the version list")

	fake.SetManifest(200, ManifestPage())
}

// scenarioFailedInstall installs a version whose pixi always fails, then a
// version the manifest does not list. Neither may leave a lock file or a
// partial install behind (issue #4): vfox removes them only when the hooks
// report an error instead of exiting the process.
func scenarioFailedInstall(t *testing.T, s *Sandbox, fake *FakeGitHub) {
	s.AddPlugin(t)
	fake.SetManifest(200, ManifestPage("99.0.0"))
	fake.SetAsset(s.Artifact.PixiAsset, s.Artifact.PixiArchive)
	mirror := map[string]string{"GITHUB_URL": fake.URL()}

	failed := s.Vfox(t, mirror, "install", "--yes", "clang@99.0.0")
	requireFailure(t, failed, "install with a failing pixi")
	requireOutput(t, failed, "install with a failing pixi", "Failed to execute command")
	s.requireNoLeftovers(t, "99.0.0")

	unlisted := s.Vfox(t, mirror, "install", "--yes", "clang@1.0.0")
	requireFailure(t, unlisted, "install of an unlisted version")
	requireOutput(t, unlisted, "install of an unlisted version", "Unsupported version: 1.0.0")
	s.requireNoLeftovers(t, "1.0.0")
}

// requireNoLeftovers fails the test when a failed install of version left its
// installing marker or its version directory behind: vfox then reports the
// version as installed or hides it, and a retry starts from a broken state.
// The .lock file is not checked: vfox keeps it after every install, as an OS
// lock whose holder has exited, so its presence proves nothing.
func (s *Sandbox) requireNoLeftovers(t *testing.T, version string) {
	t.Helper()
	for _, name := range []string{".v-" + version + ".installing", "v-" + version} {
		if s.T.Exists(t, s.T.Join(s.InstallDir(), name)) {
			t.Errorf("after a failed install of %s, %s is still there", version, s.T.Join(s.InstallDir(), name))
		}
	}
}

// scenarioInstall installs the newest version of the real manifest, in a HOME
// with a space (issue #5), then moves VFOX_HOME and checks the recovery (issue #30).
func scenarioInstall(t *testing.T, s *Sandbox) {
	requireHomeWithSpace(t, s)
	s.AddPlugin(t)

	search := s.VfoxRetry(t, nil, "search", "clang")
	requireStatus(t, search, 0, "vfox search clang")
	versions := ParseVersions(search.Output)
	if len(versions) == 0 {
		t.Fatalf("vfox search clang listed no version:\n%s", search.Output)
	}
	latest := versions[0]

	install := s.VfoxRetry(t, nil, "install", "--yes", "clang@"+latest)
	requireStatus(t, install, 0, "vfox install clang@"+latest)
	// pixi publishes the SHA-256 of its archive, so vfox checks the download and prints no warning.
	requireOutput(t, install, "vfox install clang@"+latest, "Verifying checksum")
	requireNoOutput(t, install, "vfox install clang@"+latest, "Checksum is not provided")

	relative := s.T.Join("v-"+latest, "clang-"+latest, "bin", s.T.Exe("clang"))
	clang := s.T.Join(s.InstallDir(), relative)
	version := s.T.Run(t, nil, clang, "--version")
	requireStatus(t, version, 0, clang+" --version")
	requireOutput(t, version, clang+" --version", "clang version "+latest)
	requireCxx(t, s, latest)

	// Move just VFOX_HOME. The launchers move with it but still point at the old environment.
	moved := s.T.Join(s.Home, "moved .vfox")
	s.T.Rename(t, s.VfoxHome, moved)
	s.VfoxHome = moved
	launcher := s.T.Join(s.InstallDir(), relative)
	if !s.T.Exists(t, launcher) {
		t.Fatalf("missing launcher after moving VFOX_HOME: %s", launcher)
	}
	stale := s.T.Run(t, nil, launcher, "--version")
	requireFailure(t, stale, "clang --version after moving VFOX_HOME")

	reinstall := s.VfoxRetry(t, nil, "install", "--reinstall", "--yes", "clang@"+latest)
	requireStatus(t, reinstall, 0, "vfox install --reinstall clang@"+latest)
	// vfox 1.1.0 on Windows needs the .exe suffix for exec.
	recovered := s.Vfox(t, nil, "exec", "clang@"+latest, "--", s.T.Exe("clang"), "--version")
	requireStatus(t, recovered, 0, "vfox exec after reinstall")
	requireOutput(t, recovered, "vfox exec after reinstall", "clang version "+latest, "InstalledDir: "+s.InstallDir())
}

// requireCxx builds and runs a C++ program with the installed clang++ (issue #28). The
// program prints the version of its compiler, so another clang++ on PATH does not pass.
func requireCxx(t *testing.T, s *Sandbox, version string) {
	t.Helper()
	const program = `#include <iostream>
#include <string>
int main() { std::cout << "built by " << std::string(__clang_version__) << std::endl; }
`
	host := filepath.Join(t.TempDir(), "main.cpp")
	if err := os.WriteFile(host, []byte(program), 0o644); err != nil {
		t.Fatal(err)
	}
	source, built := s.T.Join(s.Home, "main.cpp"), s.T.Join(s.Home, s.T.Exe("main"))
	s.T.Put(t, host, source)
	build := s.Vfox(t, nil, "exec", "clang@"+version, "--", s.T.Exe("clang++"), source, "-o", built)
	requireStatus(t, build, 0, "clang++ main.cpp")
	ran := s.T.Run(t, nil, built)
	requireStatus(t, ran, 0, built)
	requireOutput(t, ran, built, "built by "+version)
}

// scenarioDetect puts a clang in a folder that CONDA_PREFIX names, then links it
// with `vfox link --detect clang`, as a user with a system LLVM would. The folder
// is inside the sandbox, so the runner's own installs stay out of the result.
//
// The Windows suite does not use ProgramFiles for this. On windows-latest the
// variable did not reach the plugin, although the other variables of the sandbox
// did, and the search found the runner's Visual Studio and LLVM instead. The
// ProgramFiles folders are covered by the offline tests of the plugin instead.
func scenarioDetect(t *testing.T, s *Sandbox) {
	s.AddPlugin(t)

	root := s.T.Join(s.Home, "conda env")
	env := map[string]string{"CONDA_PREFIX": root}
	s.T.Put(t, s.Artifact.Clang, s.T.Join(root, "bin", s.T.Exe("clang")))

	linked := s.Vfox(t, env, "link", "--detect", "clang", "--yes")
	requireStatus(t, linked, 0, "vfox link --detect clang --yes")
	requireOutput(t, linked, "vfox link --detect clang --yes", FakeClangVersion)

	listed := s.Vfox(t, env, "list", "clang")
	requireStatus(t, listed, 0, "vfox list clang")
	requireOutput(t, listed, "vfox list clang", FakeClangVersion)

	again := s.Vfox(t, env, "link", "--detect", "clang", "--yes")
	requireStatus(t, again, 0, "vfox link --detect clang --yes, again")
	requireOutput(t, again, "vfox link --detect clang --yes, again", "No new clang installations found.")
}

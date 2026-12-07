{
	description = "Shared agent skills, their Bash tooling, and the suite that proves it";

	inputs = {
		nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
		# capture.bash is Peter's canonical stdout/stderr/exit-code primitive. It
		# is consumed as a flake input rather than vendored so the suite keeps
		# testing the real thing instead of a copy that can silently drift.
		dotfiles = {
			url = "github:pmarreck/dotfiles";
			flake = false;
		};
	};

	outputs = { self, nixpkgs, dotfiles }:
		let
			systems = [
				"x86_64-linux"
				"aarch64-linux"
				"aarch64-darwin"
			];
			forAllSystems = nixpkgs.lib.genAttrs systems;
			pkgsFor = system: nixpkgs.legacyPackages.${system};
			# Every external executable the suite is allowed to use. The build
			# sandbox supplies exactly these and nothing else, so a dependency
			# that is only satisfied by a globally installed tool fails here
			# rather than surviving as a false green.
			suiteTools = pkgs: with pkgs; [
				bash
				coreutils
				diffutils
			fd
				findutils
				gawk
				gitMinimal
				gnugrep
				gnused
				# lua-cjson: hook scripts parse the JSON payloads Claude Code
				# and Codex send on stdin (writing-rust/scripts).
				(luajit.withPackages (ps: [ ps.cjson ]))
				ripgrep
				] ++ pkgs.lib.optionals pkgs.stdenv.isLinux [ pkgs.bubblewrap ];
		in {
			checks = forAllSystems (system:
				let pkgs = pkgsFor system;
				in {
					test = pkgs.runCommand "llm-skills-test"
						{
							src = self;
							nativeBuildInputs = suiteTools pkgs;
							# Resolved by the tests instead of $HOME/dotfiles, which
							# does not exist in the sandbox.
							CAPTURE_LIB = "${dotfiles}/bin/src/capture.bash";
						}
						''
							cp -r "$src" ./repo
							chmod -R u+w ./repo
							cd ./repo

							# The Linux build sandbox has no /usr/bin/env, so every
							# `#!/usr/bin/env bash` script is unrunnable until its
							# shebang is rewritten to a store path.
							patchShebangs ./test ./install ./tests ./bin \
								./memories/scripts ./onboard/scripts \
								./writing-nix/scripts ./writing-rust/scripts ./planning-work/scripts ./test-isolation/scripts

							# The suite writes sandboxes under TMPDIR and needs a
							# writable HOME; the sandbox provides neither by default.
							export HOME="$TMPDIR/home"
							mkdir -p "$HOME"

							# Several tests init throwaway Git repos; Git refuses to
							# commit without an identity.
							export GIT_CONFIG_GLOBAL="$TMPDIR/gitconfig"
							git config --global user.email "test@example.invalid"
							git config --global user.name "llm-skills test"
							git config --global init.defaultBranch yolo

							# Zone names are unresolvable without the tz database, so
							# TZ=Asia/Kolkata would silently fall back to UTC and make
							# the migrator's local-time assertion pass for the wrong
							# reason.
							export TZDIR="${pkgs.tzdata}/share/zoneinfo"

							# `nix build` copies tracked files but not .git, so
							# assertions that ask Git about this repo (check-ignore,
							# core.hooksPath) have nothing to query. Reconstitute a
							# real repository from the copied tree; .gitignore is
							# tracked, so Git's own ignore engine still evaluates the
							# committed rules rather than a grep approximation.
							git init -q .
							git add -A
							git commit -qm "sandbox checkout"

							# about-peter is deliberately a directory symlink into the
							# sibling PRIVATE llm-skills-private repo, which by design is
							# absent here. Stand up a placeholder sibling with a real
							# SKILL.md so CI mirrors a provisioned machine; Codex follows
							# skill-directory links but rejects a symlinked SKILL.md file.
							mkdir -p ../llm-skills-private/about-peter
							printf '%s\n' \
								'---' \
								'name: about-peter' \
								'description: Placeholder standing in for the private context pack during CI.' \
								'---' \
								> ../llm-skills-private/about-peter/SKILL.md

							./test
							touch "$out"
						'';

					# The writing-elm example, built and verified offline the way the
					# skill tells projects to: a nixpkgs update that breaks the
					# example's build, tests or elm-review turns CI red.
					writing-elm-example = import ./writing-elm/examples/default.nix { inherit pkgs; };
					writing-elm-example-checks = import ./writing-elm/examples/checks.nix { inherit pkgs; };

					# The writing-lean examples, compiled with nixpkgs' Lean and audited for
					# sorry and nonstandard axioms: a Lean update that breaks a worked
					# example or its lemma names turns CI red.
					writing-lean-examples = import ./writing-lean/examples/checks.nix { inherit pkgs; };

					# The writing-roc examples, checked, tested and built with the pinned
					# Roc 0.1.0 release binary, including a wasm32 platform with a Zig
					# host run in Node.js: a compiler or Zig change that breaks the
					# documented recipe turns CI red.
					writing-roc-examples = import ./writing-roc/examples/checks.nix { inherit pkgs; };

					# The writing-roc-joy example, built offline against the pinned Joy and
					# joy-html tarballs and run in headless Chromium with Joy's runtime.
					writing-roc-joy-examples = import ./writing-roc-joy/examples/checks.nix { inherit pkgs; };

					# The writing-webassembly-text examples: hand-written WAT modules
					# validated, then tested in two engines, wasmtime and Node's V8,
					# so a feature one engine lacks turns CI red instead of shipping.
					writing-webassembly-text-examples = pkgs.runCommand "writing-webassembly-text-examples"
						{ nativeBuildInputs = [ pkgs.bash pkgs.coreutils pkgs.diffutils pkgs.wasm-tools pkgs.wasmtime pkgs.nodejs ]; }
						''
							export HOME="$TMPDIR" # wasmtime writes its compilation cache under HOME
							bash ${./writing-webassembly-text/scripts}/check-examples ${./writing-webassembly-text/examples}
							touch "$out"
						'';
				}
				# The writing-webassembly examples (WAT and WAST, a WASI sandbox, and
				# the WASI temp_dir trap), built and run under wasmtime offline.
				// pkgs.lib.mapAttrs'
					(name: check: pkgs.lib.nameValuePair "writing-webassembly-${name}" check)
					(import ./writing-webassembly/examples { inherit pkgs; }));

			devShells = forAllSystems (system:
				let pkgs = pkgsFor system;
				in {
					default = pkgs.mkShell {
						packages = suiteTools pkgs ++ [ pkgs.shellcheck ];
					};
				});
		};
}

opencode-podman
====

[opencode](https://opencode.ai/) for the security-conscious: run the opencode
terminal agent in a rootless [podman](https://podman.io/) container.

This is a fork of [claude-podman](https://github.com/EvanCarroll/claude-podman)
adapted for opencode.

Installation
----

First, download and install podman. Then install the script with curl into
`~/.local/bin`:

```sh
# Replace with your repo name
REPO=ingby/opencode-podman
mkdir -p ~/.local/bin
curl -fsSL "https://raw.githubusercontent.com/$REPO/refs/heads/main/bin/opencode" |
  sed "s|^REPO_NAME=.*|REPO_NAME=$REPO|" > ~/.local/bin/opencode-podman
chmod +x ~/.local/bin/opencode-podman
```

Make sure `~/.local/bin` is in your `PATH`, then you can just run `opencode-podman`.

Benefits
----

This provides the following benefits:

* opencode only gets file access to
	* Files in the present working directory
	* `$HOME/.config/opencode` (config)
	* `$HOME/.local/share/opencode` (auth, sessions)
	* `$HOME/.local/state/opencode` (state)
* opencode can only execute the files that exist in the image.

This image runs in rootless podman, and even inside rootless podman it runs as
a non-root user inside the container.

Supply chain hardening
----

The image does **not** use opencode's `curl | bash` installer, and opencode
cannot update itself:

* The build downloads a single, explicitly pinned release tarball
  (`opencode-linux-*-musl.tar.gz`) from GitHub. The version **and** its
  sha256 checksum are committed in `devops/build-image.sh`; the build fails
  if the downloaded artifact does not match.
* Autoupdate is disabled three ways:
	* `OPENCODE_DISABLE_AUTOUPDATE=true` is baked into the image (authoritative
	  — it wins even if a mounted config says otherwise).
	* The image ships `~/.config/opencode/opencode.json` with
	  `"autoupdate": false`, and the wrapper writes the same config on the
	  host if none exists yet.
	* The binary lives at `/usr/local/bin/opencode`, owned by root, so the
	  container user could not overwrite it anyway.

To upgrade opencode, run `devops/upgrade-opencode.sh VERSION` — it downloads
the release tarballs, updates the pinned version and sha256 values in
`devops/build-image.sh`, and rebuilds the image.

To rebuild the image on GitHub, push to `main`. In case the workflow does not
run automatically, start the **Build and Push Image** workflow manually from
the *Actions* tab (*Run workflow*). It builds the image, runs
`tests/test-image.sh`, and pushes it to GitHub Container Registry (see
`.github/workflows/build-and-push.yml`).

Image cleanup
----

The **Purge Old Images** workflow runs monthly at 00:00 UTC and can also be
started manually. It deletes GHCR `opencode` package versions older than 30
days while retaining the newest version and the version tagged `latest`.
The workflow uses the repository's `GITHUB_TOKEN` with package write
permission; no additional registry credentials are required.

Customizing the runtime
----

Need to add packages to the container, or run an init script? no problem

```
--apk-packages foo,bar,baz # adds packages foo, bar, baz, with apk
--init-script  ./foobar.sh # copies foobar.sh into the container and executes it as root
```


For example, let's say you're using kubernetes and you do want opencode to be
able to troubleshoot it.

```sh
opencode-podman \
	--apk-packages kubectl \
	--podman-arg "-v $HOME/.kube/config:/home/opencode/.kube/config"
```

Sharing a network with another container
----

By default the container uses podman's rootless network and can't reach other
containers by name. Use `--network NAME` to join a dedicated, user-defined
podman network (it's created automatically if it doesn't exist). Any other
container on the same network is then reachable from inside by its container
name, thanks to podman's built-in DNS.

```sh
# Start the service opencode should reach, on a shared network
podman run -d --name myservice --network opencode-net some/image

# Run opencode on the same network (creates opencode-net if needed)
opencode-podman --network opencode-net
```

Inside the container, opencode can now reach the service at
`http://myservice:<port>`.

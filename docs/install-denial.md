# Install on Denial

Denial's Plugin Manager installs a plugin from this repository by its Git URL
and its folder. It compiles the plugin into your shell with the SDK of your
Denial; you set up nothing else. The plugins target Denial 0.7.15.

## With the Plugins app

1. Open Plugins and choose **Add plugin**.
2. Enter `https://github.com/simonwjackson/denial-plugins.git` and choose
   **Find plugins**.
3. Choose the package, for example `caffeine`, then **Add plugin**.
4. Review the selection and choose **Apply**.

**Advanced options** in the same dialog take a branch, tag or commit.

## With the command line

```sh
denial-plugins --path plugins/caffeine add https://github.com/simonwjackson/denial-plugins.git
denial-plugins apply
```

Add `--ref TAG_OR_COMMIT` before `add` to take a fixed revision. Apply keeps
the commit it built from. To move to the newest commit:

```sh
denial-plugins apply --update
```

To take a plugin out:

```sh
denial-plugins remove caffeine
denial-plugins apply
```

`denial-plugins undo` goes back to the plugins that ran before.

## The catalog

`plugins.yaml` lists every plugin here in Denial's catalog format. Denial's
own catalog is `denialwm/denial-plugins`; installing by URL, as above, does
not need a catalog.

## When Plugin Manager cannot apply

A Denial whose shell is built from source, such as Simon's phone, turns away
compositions that Plugin Manager builds from the release kit. Build those
plugins into the shell with Nix instead: [install-nixos.md](install-nixos.md).

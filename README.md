# Liquid Silhouette

A real-time TouchDesigner piece: a webcam silhouette (no real appearance shown) rendered as dark liquid metal that keeps melting and dripping down.

![preview](docs/preview.jpg)

- Setup, how it works, controls, and troubleshooting (Korean): **[HANDOFF.md](HANDOFF.md)**
- Quick start: `powershell -ExecutionPolicy Bypass -File setup.ps1` → open `bootstrap.toe` in TouchDesigner → run `exec(open(project.folder + '/td/build_network.py').read())` in the Textport.

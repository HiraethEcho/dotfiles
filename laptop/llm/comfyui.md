# Local Pose Gallery + ComfyUI (Radeon 880M)

Run `pose-gallery` to start the stack and open [Studio](http://127.0.0.1:5173/studio). Use `pose-gallery start` for no browser, `status` for connectivity, `logs` for user service logs, or `stop` to stop both user units. Wait for active jobs to finish first. The wrapper reuses an existing ComfyUI on `127.0.0.1:8188`; `stop` leaves manually started processes alone. Neither service starts at login.

## Generate from references

1. In Studio choose **自由组合**. Pick an original character portrait and pose. Leave the costume empty to keep the original outfit, or select a replacement. The optional slot applies to Studio only. Use the mannequin option first.
2. Check **接口配置** at `/settings`. New browser profiles default to **ComfyUI**, `/comfy`, and the custom Noct Q API workflow. The local Vite config preserves existing settings. If needed, import `workflows/noctq-gallery.api.json` manually. Map prompt → 4, portrait → 10, costume → 11, pose → 12, stitched → none. Use the same browser origin (`127.0.0.1`, not `localhost`).
3. Write a prompt describing the scene and each reference's role. Generate one image. Local outputs go to `~/.local/share/comfyui/output/`. Studio stores its own history in the browser. The optional cloud providers and external assets are not offline features.

For one image, open [ComfyUI](http://127.0.0.1:8188), load `noctq-edit` from Workflows, choose a file in Load Image, edit the prompt and run. `noctq-gallery` is the three-image canvas. Select all three files before running it. Only import `.api.json` files in Studio, not the canvas files. The templates use a 512-pixel reference budget, 10 Euler steps, CFG 1 and the first image's aspect ratio. Use similarly framed references. The edit node does not guarantee exact poses.

## Recreate on this laptop

Requires the `comfyui` AUR package, a working ROCm venv, Node with native TypeScript support (tested Node 26), pnpm, Git, curl and xdg-utils. Keep `/mnt/extra` mounted. `/etc/comfyui/extra_model_paths.yaml` points at `/mnt/extra/models/comfyui/` with these subdirectories and files:

- `diffusion_models/NoctQ_V4_int8_convrot.safetensors`
- `text_encoders/qwen3vl_8b_int8_convrot.safetensors`
- `vae/qwen_image_2.1_vae_bf16.safetensors`

Keep HF snapshots backing the symlinks. The model is for non-commercial use. The project checkout used here was `b32ad4dbb17cedd50ff4735730bc8f076552dbda`. Review changes before upgrading, particularly the Studio settings schema and node mappings.

```bash
cd ~/dotfiles
app=/mnt/extra/opt/ai-pose-gallery-zh
git clone --depth 1 https://github.com/anhao/ai-pose-gallery-zh.git "$app"
(cd "$app" && pnpm install --frozen-lockfile)
mkdir -p ~/.config/systemd/user ~/.local/bin ~/.local/share/comfyui/{input,output,user/default/workflows}
ln -s "$PWD"/laptop/llm/{comfyui,pose-gallery}.service ~/.config/systemd/user/
# The launcher lives directly in ~/.local/bin, outside this repo.
test -x ~/.local/bin/pose-gallery
cp -n laptop/llm/workflows/noctq-{edit,gallery}.json ~/.local/share/comfyui/user/default/workflows/
systemctl --user daemon-reload
pose-gallery
```

The service imports upstream Vite configuration without patching the checkout. `/comfy` proxies requests to the loopback backend. No wildcard CORS, custom nodes or extra model downloads are required. The wrapper launches both units; the gallery unit alone serves only the web app. To update an existing Studio profile after an API workflow change, reimport the JSON in Settings.

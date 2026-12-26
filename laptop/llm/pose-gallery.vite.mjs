import { readFileSync } from 'node:fs'
import upstream from '/mnt/extra/opt/ai-pose-gallery-zh/vite.config.ts'

// Seed only a new browser profile. Keep subsequent changes in Studio's settings.
const workflow = JSON.parse(readFileSync(new URL('./workflows/noctq-gallery.api.json', import.meta.url)))
const defaults = {
  activeProvider: 'comfyui',
  providers: { comfyui: { baseUrl: '/comfy' } },
  comfyuiParams: {
    configVersion: 3, workflowPreset: 'custom', workflowJson: JSON.stringify(workflow),
    promptNodeId: '4', portraitNodeId: '10', costumeNodeId: '11', poseNodeId: '12',
    stitchedNodeId: 'none', randomizeSeed: true, timeoutSec: 1200,
  },
}

export default {
  ...upstream,
  plugins: [...upstream.plugins, {
    name: 'local-noctq-defaults',
    enforce: 'pre',
    // Studio uses emptyValue for optional slots. Scope this to our saved graph,
    // including existing browser profiles, without modifying the gallery checkout.
    transform(code, id) {
      const file = id.split('?')[0]
      if (file.endsWith('/src/services/aiShared.ts')) {
        return code.replace("...(classType === 'LoadImageGoohai' ?", `...(id === '11' && parsed['8']?.inputs?.filename_prefix === 'noctq-gallery' && parsed['4']?.class_type === 'TextEncodeQwenImage21' ? { emptyValue: '' } : {}), ...(classType === 'LoadImageGoohai' ?`)
      }
      if (file.endsWith('/src/services/aiGenerator.ts')) {
        const marker = 'workflow[slot.nodeId].inputs.image = emptyValue'
        return code.replace(marker, `if (emptyValue === '' && slot.nodeId === '11') {
          const encoder = workflow['4'].inputs
          encoder['images.image_2'] = encoder['images.image_3']
          delete encoder['images.image_3']
          delete workflow['11']
          continue
        }
        ${marker}`).replace('inputs[field] = prompt', `inputs[field] = !workflow['11'] && workflow['8']?.inputs?.filename_prefix === 'noctq-gallery'
          ? prompt + '\\nImage 1 supplies the character and original outfit. Keep the character fully clothed. Use image 2 only for the pose.'
          : prompt`)
      }
    },
    transformIndexHtml() {
      const data = JSON.stringify(JSON.stringify(defaults)).replaceAll('<', '\\u003c')
      return [{
        tag: 'script', injectTo: 'head-prepend',
        children: `{
          const key = 'pose_atlas_api_config_v3';
          if (localStorage.getItem(key) === null) localStorage.setItem(key, ${data});
        }`,
      }]
    },
  }],
}

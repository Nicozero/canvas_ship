# Google Colab Graphics Testing

The repository includes `tools/colab_graphics_test.ipynb`, a Google Colab notebook for repeatable Godot 4.8 validation and visual capture.

## What it does

1. Clones the public repository and installs the official Godot 4.8 stable Linux editor binary.
2. Imports the project and runs the documented GDScript compile check, regression runner, touch/radial/playtest/timeline smoke tests, and a short main-scene runtime smoke test.
3. Starts a selected scene under Xvfb with Mesa software OpenGL and captures a short AVI using Godot's `--write-movie` option.
4. Extracts representative PNG frames and a contact sheet, then bundles logs and images into a ZIP for review in the DANKYANZ ChatGPT project conversation.
5. Optionally sends the contact sheet to a vision-capable OpenAI API model for an initial visual QA critique (requires the user's own API key and may incur charges).

## Open and run

Open [the notebook on GitHub](../tools/colab_graphics_test.ipynb), choose **Open in Colab**, then run the cells from top to bottom. The default capture scene is `res://scenes/main.tscn`; change `SCENE_TO_CAPTURE` to `res://scenes/main_menu.tscn` to inspect the main menu.

## Important boundaries

- The notebook does not establish a live connection to this specific ChatGPT conversation. Attach the exported review ZIP (or its PNGs) to the project conversation so the assistant can inspect the actual pixels.
- The optional API review is a separate OpenAI API request using the user's API key; it is not the same conversation, does not share this project's chat context, and may incur API charges.
- Headless tests and visual capture are separate. Godot headless mode disables display/rendering, so the visual pass uses Xvfb and Mesa software rendering.
- Mesa output is a software-rendered approximation. Android GPU, touch, sensor, and device frame-pacing acceptance still require physical-device testing.
- Startup/time-based capture does not synthesize editor gestures. Add a dedicated automated test scene/input harness when a specific interaction must be captured.
- Generated output stays in Colab and is not committed to the repository.

The notebook follows the project-specific `.agents/skills/godot-gdscript/SKILL.md` and `.agents/skills/godot-gdscript-headless-testing/SKILL.md` validation guidance, plus the Godot 4.8 [command-line documentation](https://docs.godotengine.org/en/4.8/tutorials/editor/command_line_tutorial.html) and OpenAI's [image input guide](https://developers.openai.com/api/docs/guides/images-vision?api-mode=responses).

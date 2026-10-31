# Copilot custom-provider model catalogue for Bash and Zsh.
# This file is embedded in the shell profile before copilot-custom.
# Format: "model_name:max_prompt_tokens:max_output_tokens"
COPILOT_CUSTOM_MODELS=(
    "qwen3.8-max:800000:128000"
    "qwen3.8-flash:800000:128000"
    "deepseek-v4-pro-0813:800000:128000"
    "glm-5.3:800000:128000"
    "glm-5.3-flash:800000:128000"
    "qwen3.6-35b-a3b-mlx:220000:32000"
    "gemma-4-26b-a4b-it-mlx:220000:32000"
    "flint:220000:32000"
    "qwen3.6-35b-a3b-splash:220000:32000"
)
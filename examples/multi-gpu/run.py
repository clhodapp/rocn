# SPDX-License-Identifier: MIT
"""Answers a prompt with a chat model on the first GPU that ROCm sees.

Usage: run.py <model directory> [prompt...]
"""

import sys

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

model_dir = sys.argv[1]
prompt = " ".join(sys.argv[2:]) or "What does a GPU do? Answer in two sentences."

# The ROCm builds of torch reach AMD GPUs through the torch.cuda API.
device = torch.device("cuda")
properties = torch.cuda.get_device_properties(device)
print(f"GPU: {properties.name} ({properties.gcnArchName})", file=sys.stderr)

tokenizer = AutoTokenizer.from_pretrained(model_dir)
model = AutoModelForCausalLM.from_pretrained(model_dir, dtype=torch.bfloat16).to(device)

inputs = tokenizer.apply_chat_template(
    [{"role": "user", "content": prompt}],
    add_generation_prompt=True,
    return_tensors="pt",
    return_dict=True,
).to(device)
output = model.generate(**inputs, max_new_tokens=128, do_sample=False)
reply = output[0][inputs["input_ids"].shape[1] :]
print(tokenizer.decode(reply, skip_special_tokens=True))

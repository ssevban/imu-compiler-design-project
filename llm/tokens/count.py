import sys, tiktoken
encs = [tiktoken.get_encoding(n) for n in ("cl100k_base", "o200k_base")]
print("program        lang    cl100k  o200k")
for name in ("factorial", "higher_order", "syntax_tour"):
    for ext in ("imu", "py", "ml"):
        text = open(f"{name}.{ext}").read()
        print(f"{name:14} {ext:6} {len(encs[0].encode(text)):7} {len(encs[1].encode(text)):6}")

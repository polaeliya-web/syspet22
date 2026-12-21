# Stress diary

Every member runs at least **3 experiments on their own computer**
(Ubuntu, Kali, WSL or a VM). One folder per member:

```
stress-diary/
├── alice/
│   ├── cpu-20261221-101500.md     # commands, times, notes (made by tools/stress.sh)
│   ├── cpu-20261221-101500.csv    # matching history lines (made by tools/stress.sh)
│   ├── cpu-20261221-101500-during.png   # YOUR screenshot, user@host visible
│   ├── disk-....md / .csv / .png
│   └── mem-....md  / .csv / .png
└── bob/ ...
```

Run SysPet, then run each experiment and take your screenshots while it runs:

```bash
tools/stress.sh cpu your-name
```

```bash
tools/stress.sh disk your-name
```

```bash
tools/stress.sh mem your-name
```

To test the brain on your own recorded data:

```bash
bash brain/brain.sh --once evidence/stress-diary/your-name/cpu-XXXX.csv
```

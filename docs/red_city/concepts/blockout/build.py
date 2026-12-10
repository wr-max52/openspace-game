import sys, importlib, bk
for m in sys.argv[1:]:
    importlib.import_module(m)
bk.dump("scenes.json")

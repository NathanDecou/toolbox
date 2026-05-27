from pathlib import Path
import sys
import shutil
import os
import subprocess

"""
Ce script transforme le dossier de note en un site web statique (via mkdocs et mkdocs-material)
"""

MKDOCS_BIN_PATH="<PATH>" # path to mkdocs binary

def copy(from_path, to_path):
    """
    Copy content of from_path and paste to to_path.
    """
    shutil.copytree(from_path, to_path)


def create_dir_index(dirpath):
    """
    Creating an index.md file for the directory path dirpath
    The file consists of a list of link to its subdirectories and md files inside it
    """
    dirname = os.path.basename(dirpath)
    if dirname[0] == ".":  # hidden dir
        return
    files = os.listdir(dirpath)
    if "index.md" in files:
        files.remove("index.md")

    subdirs = []
    md_files = []
    for f in files:
        if os.path.isdir(os.path.join(dirpath, f)):
            subdirs.append(f)
        if f.split(".")[-1] == "md":
            md_files.append(f)

    lines = [f"# {dirname}\n"]
    if subdirs:
        lines.append("## Sections\n")
        for d in sorted(subdirs):
            if d[0] == ".":  # hidden dir
                continue
            lines.append(f"- [{d}]({d}/index.md)\n")
    if md_files:
        lines.append("## Notes\n")
        for f in sorted(md_files):
            fname = f[:-3]  # removing the .md extension
            lines.append(f"- [{fname}]({f})\n")

    index_path = Path(os.path.join(dirpath, "index.md"))
    index_path.write_text("".join(lines), encoding="utf-8")


def create_all_subdirs_index(rootpath):
    """
    Creates all index files (see create_index_file) for all the subdirectories of rootpath
    Warning: This does not create the index file for rootpath
    """
    files = os.listdir(rootpath)
    for f in files:
        if f[0] == ".":  # hidden file or dir
            continue
        fpath = os.path.join(rootpath, f)
        if os.path.isdir(fpath):
            create_dir_index(fpath)
            create_all_subdirs_index(fpath)


def inject_mkdocs_conf(dest):
    """
    Inject a mkdocs.yml file to the dest dir
    """
    import yaml

    conf = {
        "site_name": "Mes notes",
        "theme": {
            "name": "material",
            "features": ["navigation.path", "navigation.indexes"],
        },
        "plugins": ["offline", "search"]
    }
    with open(os.path.join(dest, "mkdocs.yml"), "w") as f:
        yaml.dump(conf, f)


def build_site(sitepath, outputdir):
    output = subprocess.run([MKDOCS_BIN_PATH, "build"], capture_output=True, cwd=sitepath)
    if output.stdout:
        print("Building standard output :")
        print('\033[93m' + output.stdout.decode() + '\033[0m')
    if output.stderr:
        print("Building error output :")
        print('\033[91m' + output.stderr.decode() + '\033[0m')
    shutil.copytree(os.path.join(sitepath, "site"), outputdir)

if __name__ == "__main__":
    if len(sys.argv) < 3:
        print(f"Usage : python3 {sys.argv[0]} <note path> <output dir>")
        exit(-1)
    input_path = sys.argv[1]
    output_dir = sys.argv[2]
    tempdir = "tempdir_build_site"
    print("Starting building website...")
    print("Creating temp working dir and copying notes in it")
    if os.path.exists(tempdir):
        print(f"{tempdir} already exists ! Quitting")
        exit(-2)
    os.makedirs(tempdir)
    copy(input_path, os.path.join(tempdir, "docs"))
    print("Creating index files")
    create_dir_index(tempdir)
    create_all_subdirs_index(tempdir)
    print("Injecting mkdocs config")
    inject_mkdocs_conf(tempdir)
    print("Building website")
    build_site(tempdir, output_dir)
    print("Removing tempdir")
    shutil.rmtree(tempdir)
    print(f"Site built in {output_dir}")

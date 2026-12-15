import std/[unittest,os,tempfiles]
import ../src/sources

suite "Library connections":
  test "detect local collections, preserve manual folders and unlink cleanly":
    let dir = createTempDir("sources-", "", getAppDir())
    defer: removeDir(dir)
    let target = dir/"Sylphia"
    let source = dir/"SoundSpacePlus/maps"
    createDir(target)
    createDir(source)
    createDir(dir/"Rhythia2/maps/default")
    writeFile(source/"a.sspm","placeholder")
    writeFile(dir/"Rhythia2/maps/default/b.phxm","placeholder")
    writeFile(target/"map_folders.txt","existing")
    let items = sourcesFor(dir,target)
    check items.len == 2
    check items[0].files == 1 and items[1].files == 1
    toggleLink(target,items[0])
    let changed = sourcesFor(dir,target)
    check changed[0].linked and not changed[1].linked
    toggleLink(target,changed[0])
    check linkedRoots(target).len == 0
    check readFile(target/"map_folders.txt") == "existing"
    check readFile(source/"a.sspm") == "placeholder"
  test "custom subfolder is found and an empty collection can be previewed":
    let dir = createTempDir("custom-", "", getAppDir())
    defer: removeDir(dir)
    createDir(dir/"maps")
    let entries = sourcesFor(dir,dir/"Sylphia",dir/"maps")
    check entries.len==1 and entries[0].files==0

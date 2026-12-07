# Noway

iOS 16 越狱插件工程，按 rootless / roothide 打包。

## KeyboardPaste（键盘快捷粘贴）

键盘弹出时在键盘空白区注入“粘贴”按钮，点击把剪贴板文本插入当前输入框。

- 键盘由 `com.apple.UIKitSystem` 渲染，按钮注入在该进程；`com.apple.springboard` 持有
  `SBKeyboard` 并完成 `insertText:` 插入，两边通过 Darwin 通知传递请求（token 去重）。
- 最低系统：iOS 16.0；编译 SDK 16.5；架构 `arm64 arm64e`。
- 包名 `com.keyboardpaste`，类前缀 `KeyboardPaste`，函数前缀 `keyboard_paste`。

### 编译

```sh
export THEOS=~/theos            # roothide 打包需使用 roothide/theos
cd <repo>
sh build.sh roothide            # 默认 roothide；sh build.sh all 构建三种环境
dpkg-deb -I packages/*.deb
```

推送后 GitHub Actions 会按 roothide 矩阵自动构建并发布 Release。

### 结构

| 路径 | 说明 |
|---|---|
| `Hooks/KeyboardPasteKeyboard.xm` | UIKitSystem：按钮注入与布局 |
| `Hooks/KeyboardPasteMain.xm` | SpringBoard：插入逻辑、兜底按钮、入口 |
| `Sources/` | 配置、路径（jbroot/ROOT_PATH）、进程间桥接、按钮类 |
| `Headers/` | 私有类声明（SBKeyboard、UIKeyboard 内部类） |
| `KeyboardPastePrefs/` | 设置面板 |
| `KeyboardPaste.plist` | 注入过滤器 |

### 待真机验证

1. iOS 16 在键盘进程读取 `UIPasteboard.hasStrings` 是否触发“允许粘贴”提示。
2. `SBKeyboard.owner` 能否稳定取到前台 App 的第一响应者。

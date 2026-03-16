# 仓颉（Cangjie）编程语言规则手册

> 供子代理使用，将 ArkTS 代码翻译为仓颉代码时参考。
> 来源：官方文档 docs.cangjie-lang.cn + 社区博客，2026-03 整理。

---

## 1. 基础语法

### 1.1 变量声明
```cangjie
let x: Int64 = 42          // 不可变（类似 const）
var y: Int64 = 0            // 可变
let name = "hello"          // 类型推断
var count = 0               // 类型推断
```

### 1.2 基本数据类型
| 类型 | 说明 |
|------|------|
| `Int8/16/32/64` | 有符号整数 |
| `UInt8/16/32/64` | 无符号整数 |
| `Float32/Float64` | 浮点数 |
| `Bool` | 布尔值 `true/false` |
| `Char` | 单个字符 |
| `String` | 字符串 |
| `Unit` | 无返回值（类似 void），值为 `()` |
| `Nothing` | 永远不返回（break/continue/throw 的类型） |

### 1.3 字符串插值
```cangjie
let name = "World"
println("Hello, ${name}!")          // 用 ${expr}
println("1 + 2 = ${1 + 2}")
```

### 1.4 区间（Range）
```cangjie
for (i in 1..=100) { ... }    // 闭区间 [1, 100]
for (i in 0..10) { ... }      // 半开区间 [0, 10) — 需确认
```

---

## 2. 控制流

### 2.1 if 表达式（有返回值）
```cangjie
let bit = if (voltage < 2.5) { zero } else { one }

if (x > 0) {
    println("positive")
} else if (x < 0) {
    println("negative")
} else {
    println("zero")
}
```

### 2.2 循环
```cangjie
// while
while (condition) { ... }

// do-while
do { ... } while (condition)

// for-in
for (i in 1..=100) { sum += i }

// for-in 带过滤
for (item in list where item > 0) { ... }

// for-in 解构元组
for ((key, value) in pairs) { ... }
```

### 2.3 match 表达式（模式匹配）
```cangjie
// 值匹配
match (x) {
    case 1 => println("one")
    case 2 => println("two")
    case _ => println("other")
}

// 带 guard
match (color) {
    case Green(g) where g < 0 => "Green = 0"
    case Green(g) => "Green = ${g}"
    case _ => "other"
}

// 无值匹配（类似 if-else chain）
match {
    case x > 0 => "positive"
    case x < 0 => "negative"
    case _ => "zero"
}
```

### 2.4 控制转移
```cangjie
break       // 退出循环
continue    // 跳过本次
return expr // 函数返回
throw e     // 抛出异常
```

---

## 3. 函数

### 3.1 函数定义
```cangjie
func add(a: Int64, b: Int64): Int64 {
    return a + b
}

// 单表达式可省略 return
func add(a: Int64, b: Int64): Int64 { a + b }

// 无返回值
func greet(name: String): Unit {
    println("Hello, ${name}")
}

// main 函数
main(): Int64 {
    println("Hello!")
    return 0
}
```

### 3.2 Lambda 表达式
```cangjie
let double = { x: Int64 => x * 2 }
let result = double(5)  // 10

// 多参数
let add = { a: Int64, b: Int64 => a + b }
```

### 3.3 尾随 Lambda
```cangjie
// 如果 lambda 是最后一个参数，可以放在括号外
list.filter() { item => item > 0 }

// 括号可省略
list.filter { item => item > 0 }
```

### 3.4 泛型函数
```cangjie
func identity<T>(value: T): T { value }
func sort<T>(array: Array<T>): Array<T> where T <: Comparable { ... }
```

---

## 4. 类型定义

### 4.1 struct（值类型，不可继承）
```cangjie
struct Point {
    let x: Float64
    let y: Float64

    public init(x: Float64, y: Float64) {
        this.x = x
        this.y = y
    }

    public func distance(): Float64 {
        (x ** 2 + y ** 2).sqrt()
    }
}

// 主构造函数简写
struct Rectangle {
    public Rectangle(let width: Int64, let height: Int64) {}
    public func area(): Int64 { width * height }
}
```

### 4.2 class（引用类型，可继承）
```cangjie
// 基本定义
class Animal {
    var name: String
    public init(name: String) {
        this.name = name
    }
    public open func speak(): Unit {
        println("...")
    }
}

// 继承用 <:
class Dog <: Animal {
    public init(name: String) {
        super(name)
    }
    public override func speak(): Unit {
        println("Woof!")
    }
}

// 抽象类
abstract class Shape {
    public func area(): Float64   // 无方法体 = 抽象方法
}
```

**class 关键修饰符：**
| 修饰符 | 含义 |
|--------|------|
| `open` | 允许被继承/重写 |
| `override` | 重写父类方法 |
| `abstract` | 抽象类/方法 |
| `sealed` | 限制继承范围到当前包 |
| `static` | 静态成员 |
| `redef` | 重新定义静态方法 |

**访问控制：**
| 修饰符 | 范围 |
|--------|------|
| `private` | 类内部 |
| `internal` | 包内（默认） |
| `protected` | 模块 + 子类 |
| `public` | 全局 |

### 4.3 interface（接口）
```cangjie
interface Drawable {
    func draw(): Unit
}

// 实现接口用 <:
class Circle <: Drawable {
    public func draw(): Unit {
        println("Drawing circle")
    }
}

// 多接口实现用 &
class MyWidget <: Drawable & Clickable {
    public func draw(): Unit { ... }
    public func onClick(): Unit { ... }
}

// 接口继承接口
interface Resizable <: Drawable {
    func resize(factor: Float64): Unit
}

// 接口默认实现
interface Greetable {
    func greet(): String { "Hello!" }
}

// 所有类型都是 Any 的子类型
```

### 4.4 enum（枚举 + 代数数据类型）
```cangjie
enum Color {
    | Red | Green | Blue
}

// 带关联值
enum RGBColor {
    | Red(Int16)
    | Green(Int16)
    | Blue(Int16)
}

// 使用
let c = RGBColor.Green(128)
match (c) {
    case Green(v) => println("green = ${v}")
    case _ => println("other")
}
```

### 4.5 extend（类型扩展）
```cangjie
extend String {
    public func reversed(): String { ... }
}
```

---

## 5. 集合类型

### 5.1 Array<T>（固定大小，可修改元素）
```cangjie
let arr = Array<Int64>([1, 2, 3])
let first = arr[0]
```

### 5.2 ArrayList<T>（动态数组）
```cangjie
let list = ArrayList<String>()
list.append("hello")
list.append("world")
let size = list.size
```

### 5.3 HashMap<K, V>
```cangjie
let map = HashMap<String, Int64>([("a", 0), ("b", 1)])
map["c"] = 2
let val = map["a"]           // 返回 ?Int64 (Option)
let has = map.contains("b")  // Bool
map.remove("a")
map.put("d", 3)

// 遍历（无序）
for ((k, v) in map) {
    println("${k}: ${v}")
}
```

### 5.4 HashSet<T>
```cangjie
let set = HashSet<Int64>([1, 2, 3])
set.put(4)
set.remove(2)
let has = set.contains(1)
```

---

## 6. 错误处理

### 6.1 Option 类型（`?T`）
```cangjie
let a: ?Int64 = Some(42)
let b: ?Int64 = None

// 解包方式1：模式匹配
match (a) {
    case Some(v) => println("${v}")
    case None => println("empty")
}

// 解包方式2：?? 默认值
let val = b ?? 0

// 解包方式3：?.  可选链
let len = str?.length

// 解包方式4：getOrThrow()
let val = a.getOrThrow()
```

### 6.2 try-catch-finally
```cangjie
try {
    let result = riskyOperation()
} catch (e: SomeException) {
    println("Error: ${e}")
} finally {
    cleanup()
}
```

### 6.3 throw
```cangjie
throw SomeException("message")
```

---

## 7. 并发编程

### 7.1 spawn + Future（轻量级线程）
```cangjie
import std.sync.*
import std.time.*

main(): Int64 {
    // spawn 创建轻量线程，返回 Future<T>
    let fut: Future<Int64> = spawn {
        sleep(Duration.second)
        return 42
    }

    // 阻塞等待结果
    let result = fut.get()
    println("result = ${result}")

    // 带超时等待
    let maybe = fut.get(1000000000)  // 1秒，单位纳秒
    // 返回 Option<T>

    // 非阻塞检查
    let check = fut.tryGet()  // Option<T>

    return 0
}
```

### 7.2 synchronized（同步块）
```cangjie
// 使用 synchronized 关键字 + ReentrantMutex
```

### 7.3 线程管理
```cangjie
let fut = spawn { ... }
let threadId = fut.thread.id
let current = Thread.currentThread
```

---

## 8. 包和导入

```cangjie
// 导入标准库
import std.sync.*
import std.time.*
import std.collection.*
import std.math.*

// 导入特定类型
import std.collection.HashMap
```

---

## 9. 鸿蒙 UI 开发（ArkUI + 仓颉）

### 9.1 基础结构
```cangjie
@Entry
@Component
class MyPage {
    @State var message: String = "Hello"

    func build() {
        Column() {
            Text(this.message)
                .fontSize(24)
            Button("Click me")
                .onClick { evt =>
                    this.message = "Clicked!"
                }
        }
        .width(100.percent)
        .height(100.percent)
    }
}
```

### 9.2 装饰器
| 装饰器 | 作用 |
|--------|------|
| `@Entry` | 页面入口 |
| `@Component` | 自定义组件 |
| `@State` | 组件内部状态，变化触发 UI 更新 |
| `@Prop` | 父→子 单向绑定 |
| `@Link` | 父↔子 双向绑定 |

### 9.3 生命周期
```cangjie
@Component
class MyComp {
    func aboutToAppear() { /* 初始化 */ }
    func build() { /* 构建 UI */ }
    func onPageShow() { /* 页面显示 */ }
    func onPageHide() { /* 页面隐藏 */ }
    func aboutToDisappear() { /* 销毁 */ }
}
```

### 9.4 常用 UI 组件
```cangjie
// 布局
Column() { ... }                    // 垂直布局
Row() { ... }                       // 水平布局
Stack() { ... }                     // 层叠布局

// 文本
Text("内容").fontSize(16).fontColor(Color.Black)

// 按钮
Button("按钮").onClick { evt => ... }

// 输入框
TextInput({ placeholder: "请输入" })
    .onChange { value => this.text = value }

// 列表
List() {
    ForEach(this.items, (item) => {
        ListItem() { Text(item) }
    }, (item) => item)
}

// 图片
Image($r("app.media.icon")).width(100).height(100)
```

### 9.5 文件后缀
- 仓颉源码文件：`.cj`
- 项目目录：`src/main/cangjie/` （替代 ArkTS 的 `src/main/ets/`）

---

## 10. ArkTS → Cangjie 对照表

| ArkTS 语法 | Cangjie 语法 |
|:-----------|:-------------|
| `let x: number = 1` | `let x: Int64 = 1` |
| `let x: string = "hi"` | `let x: String = "hi"` |
| `let x: boolean = true` | `let x: Bool = true` |
| `interface Foo { }` | `interface Foo { }` |
| `class Foo extends Bar` | `class Foo <: Bar` |
| `class Foo implements A, B` | `class Foo <: A & B` |
| `async function f()` | `spawn { ... }` + `Future<T>` |
| `await promise` | `future.get()` |
| `try { } catch(e) { }` | `try { } catch(e: Type) { }` |
| `x?.y` | `x?.y` |
| `x ?? default` | `x ?? default` |
| `` `hello ${name}` `` | `"hello ${name}"` |
| `export function` | `public func` |
| `export class` | `public class` |
| `import { X } from 'mod'` | `import mod.X` |
| `Array<T>` | `Array<T>` / `ArrayList<T>` |
| `Map<K,V>` | `HashMap<K, V>` |
| `Set<T>` | `HashSet<T>` |
| `Promise<T>` | `Future<T>` |
| `number` | `Int64` / `Float64` |
| `void` | `Unit` |
| `null` | `None`（配合 `?T` 使用） |
| `undefined` | 不存在，用 `?T` 替代 |
| `@Component struct X` | `@Component class X` |
| `@State x: type = val` | `@State var x: Type = val` |
| `.onClick(() => { })` | `.onClick { evt => ... }` |

---

## 11. 重要注意事项

1. **仓颉没有 `undefined`**，所有可空用 `?T`（Option 类型）
2. **struct 是值类型，class 是引用类型**——赋值行为不同
3. **struct 不能继承**，class 单继承 + 多接口
4. **`<:` 统一表示继承和实现**，不区分 extends/implements
5. **`&` 连接多个接口**
6. **函数参数类型注解是必须的**（不像 TS 可以省略）
7. **并发用 spawn + Future，没有 async/await 关键字**
8. **轻量线程 = 用户态协程**，创建开销极小（700ns，8KB）
9. **鸿蒙 UI 中 @Component 修饰 class（不是 struct）**
10. **文件后缀 .cj**
11. **数字类型区分 Int64/Float64 等，不像 TS 只有 number**
12. **仓颉的 `open` 类似 Kotlin：默认不可被继承/重写，需要显式标记 `open`**

---

## 12. 鸿蒙系统 API 在仓颉中的调用

> ⚠️ 这部分信息不完整，需要在实际开发中验证。

仓颉可以通过以下方式调用鸿蒙系统 API：
- **原生仓颉 SDK**：华为为仓颉提供了原生的鸿蒙 API 绑定
- **FFI 互操作**：通过 `@C` 注解调用 C/C++ 接口
- **混合开发**：仓颉和 ArkTS 可以在同一个项目中共存

鸿蒙系统 API（如 `@ohos.data.relationalStore`、`@ohos.net.http` 等）在仓颉中可能有对应的原生 API，但具体写法需要查阅华为开发者文档中的仓颉版 API 参考。

---

*最后更新：2026-03-16*

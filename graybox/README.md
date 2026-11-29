# 关卡灰盒搭建套件

**新建房间**　点「项目 → 工具 → 新建灰盒房间」，输入草稿名。场景保存到 scenes/levels/drafts，可直接 F6 单测。定稿后用「将当前房间接入章节」选择槽位。


使用 Godot 4.7.2。模板和机关扩展都在 `res://graybox/`，使用项目现有的玩家、Echo、物理层和全局输入。按 **F5** 从主菜单运行整个游戏。要单测房间，打开房间场景按 **F6**。双压板示例在 `res://scenes/levels/complete_room.tscn`。

## 搭一间新房

1. 新建草稿，或打开已有教程房间。
2. 选 World，在底部 TileMap 面板选砖。画笔画单格，矩形工具一次铺整片，右键擦除。在图源列表选「地板」「墙壁」或「方块组件」。地板里有表层、填充和单向薄板；尖刺和临时存档旗可以按格绘制，放在地面上方一格。「背景板」画在 Decor。旧地图仍使用「原始图集」。
3. 移动 `RespawnPoint` 的十字标记，首次出生和整房复位都用这个位置。标记是玩家碰撞框的左上角，当前角色高 44px，地面顶边在 Y=576 时将标记放在 Y=532。替换标记或玩家实例后，在根节点 Inspector 重新指定 **Spawn Point** 和 **Player**。
4. 把压板、门、出口和尖刺拖到 `Mechanisms`，在 Inspector 里配置。选节点时打开字段旁的节点选择器。
5. 保存并按 **F6**。按 **E** 主动死亡，重生后留下 Echo。关卡内按 **R** 清除 Echo、回到出生点并复位压力板并关闭门。通关后点 **再玩一次** 完整复位房间。保存后重新打开场景，核对布局和关联仍然有效。

| 零件 | Inspector 配置 |
| --- | --- |
| `scenes/blocks/spike_tile.tscn` | 拖到 Mechanisms，放在地面上，用 **Block Size** 调整尖刺范围。 |
| `graybox/checkpoint.tscn` | 在灰盒房间用「方块组件」画旗，或拖进 Mechanisms。玩家碰旗变绿，从接触位置开始录制；死亡时玩家和新虚影都从那里重生。碰另一面旗可换点，旧虚影保留原轨迹。R 清除存档并返回初始出生点。 |
| `graybox/respawn_point.tscn` | 模板自带。需要补回时放在房间根节点下，命名为 `RespawnPoint`。 |
| `graybox/pressure_plate.tscn` | **Block Size** 决定宽高，**Accepts Player** 和 **Accepts Echo** 决定触发对象。黄色边框标出接受脚底的位置范围，压板下方应有地面。 |
| `graybox/door.tscn` | 向 **Plate Paths** 列表添加元素，并逐项选择压板。所有板同时激活才开门。松开任意一块板后关门。 |
| `graybox/exit.tscn` | **Block Size** 调检测范围。默认常开；需要门控时才填写 **Door Path**。只有当前玩家进入才通关。 |

检查场景树中门和房间根节点的配置警告；出口仅在填写了无效的 **Door Path** 时警告。要查看已配置的双板示例，选中 `complete_room.tscn` 中的门。

## 程序对接与验收

- 复用共享的 `player`、`echo`、`respawn_point` 组和 `EchoManager.player_path`。灰盒房间调用玩家现有的出生点接口，结算与完整重载仍由房间控制器提供。
- 用两块板验证同时踩住才开门，松开任意一块后关门。验证移动出生点、绘制并保存地形砖、Echo 足部踩板、玩家可过门、门控出口只接受当前玩家，以及「再玩一次」完整复位。

`db/` 保存灰盒编辑器预览参数和配置提示。`glue/` 通过场景中序列化的引用接入共享玩家、机关和房间接口。`view/` 只依据边框参数和零件显示尺寸绘制编辑器检测范围。模块沿用既有物理优先级。

```powershell
godot --headless --path . --fixed-fps 60 --script res://graybox/tests/test_graybox_kit.gd
godot --headless --path . --fixed-fps 60 --script res://_reference/tools/test_complete_room.gd
```

## 地形与房间文字

将 `room_text.tscn` 拖到 Decor 下，在 Inspector 的 Text 中填写提示，可直接移动、复制并设置字体大小和颜色。
无需绑定门时可使用 `open_exit.tscn`。它默认开放，由当前玩家进入时触发通关。

## 可组合机关

在房间中实例化以下场景，引用通过 Inspector 设置。细黄线仅在编辑器里绘制。门的 Plate Paths 可同时绑定拉杆和压板，全部激活时开门。

| 场景 | 设置 |
|---|---|
| echo_wall.tscn | 半透明紫砖，Cells 设置宽高格数，左上角对齐网格。阻挡本体、实体箱子和移动平台。玩家虚影和组件虚影可穿过。 |
| platform.tscn | 放下即从当前位置水平往返 160 像素。调 End Offset 可改为竖直或斜向；黄线实点是起点，空心圈是终点。需要复用标记时仍可绑定 Start Point、End Point。Speed Override 可按房间设置像素/秒，0 使用数据库默认值。 |
| lever.tscn | Initially Right 控制初始朝向。向右偏时从右侧向左推，向左偏时反向推。拖到门的 Plate Paths 或传送门的 Switch Source。 |
| portal.tscn | Destination 可选标记或另一扇门。Close After Use 控制一次性关闭。可选 Switch Source 控制启用条件。关闭后角色直接穿过。 |
| box.tscn | Box Size 同步外观、碰撞和质量。压力板的 Accepts Boxes 可独立设置。 |
| color_recorder.tscn | 拖成移动平台、箱子、门、传送门、压板或拉杆的子节点。Tint 设置编辑配色和回放颜色。死亡保留本轮记录，复活后原组件复位，组件虚影重做已记录的推动、往返运动及碰撞与开关状态切换。虚影箱子可压板，虚影平台能承载，虚影拉杆和压板能驱动绑定的门，虚影传送门按录制时的开关状态传送角色。R 清除记录。 |

速度、密度、推力、拨杆行程和影像透明度集中在 db/mechanisms.tres。新房间使用 base_level.tscn 的 EchoManager，虚影逐帧重做方向输入、起跳和松键。它会在当前房间重新碰撞、受重力并乘坐实际接触的平台，并根据它当时遇到的传送门状态决定是否传送。

### 光照组件

| 场景 | Inspector 配置 |
| --- | --- |
| `graybox/flashlight.tscn` 手电筒 | 拖到 `Mechanisms`，摆放位置即刷新点。玩家接触自动携带，死亡原地掉落。掉落时只发微光，碰尖刺或跌出房间会返回刷新点。 |
| `graybox/light_sensor.tscn` 光感应器 | `Trigger At` 选择半电或满电。电池按实际收到的光显示空、半电或满电，半电和满电都有微光。以电池中心为感应点，可调 `Detection Offset`。把光感应器拖到门的 `Plate Paths`、传送门的 `Switch Source` 或升降台的 `Trigger Paths` 即可接线。 |
| `graybox/lift.tscn` 升降台 | 起终点与移动平台同样使用 `Start Point`、`End Point` 或 `End Offset`。`Trigger Paths` 可接压力板、拉杆和光感应器。全部开关激活时循环，中途失去触发则回到起点。需要沿用移动平台的自动往返时，清空接线并启用 `Automatic When Unwired`。 |
| `graybox/brazier.tscn` 火盆 | 保留引燃、燃烧和熄灭时长配置。点燃后能激活满档光感应器。 |

半档感应器接受角色微光及满档光源。满档接受携带的手电、固定火把和达到有效亮度的火盆。虚影重放录像中的携带时段，接力供光时仍可拾取场景中的实体手电。

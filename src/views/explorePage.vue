<template>
  <div class="explore">
    <div class="cultivate" v-if="monster.name">
      你遇到了
      <span class="el-tag el-tag--danger" @click="openMonsterInfo" v-text="monster.name" />
      <div class="battle-stage" :class="{ 'screen-shake': isScreenShaking }">
        <div class="combat-card player-side" :class="playerCardFx">
          <div class="card-name">{{ player.name || '道友' }}</div>
          <el-progress :percentage="playerHealthPercent" :stroke-width="14" :show-text="false" status="success" />
          <div class="card-hp">
            {{ formatNumberToChineseUnit(Math.max(0, player.health)) }} /
            {{ formatNumberToChineseUnit(Math.max(1, player.maxHealth || 1)) }}
          </div>
        </div>
        <div class="battle-center">
          <div class="vs">VS</div>
          <div class="battle-tip">{{ battleTip }}</div>
        </div>
        <div class="combat-card monster-side" :class="monsterCardFx">
          <div class="card-head">
            <div class="monster-portrait" :style="monsterPortraitStyle" aria-hidden="true" />
            <div class="card-name">{{ monster.name }}</div>
          </div>
          <div class="monster-body-wrap">
            <div class="monster-body" :class="`monster-body--${monsterArchetype}`" :style="monsterPortraitStyle" aria-hidden="true">
              <span class="monster-core"></span>
              <span class="monster-limb limb-a"></span>
              <span class="monster-limb limb-b"></span>
              <span class="monster-limb limb-c"></span>
            </div>
          </div>
          <el-progress :percentage="monsterHealthPercent" :stroke-width="14" :show-text="false" status="exception" />
          <div class="card-hp">
            {{ formatNumberToChineseUnit(Math.max(0, monster.health)) }} /
            {{ formatNumberToChineseUnit(Math.max(1, monster.maxHealth || 1)) }}
          </div>
        </div>
        <transition-group name="damage-float" tag="div" class="damage-layer">
          <span
            v-for="item in damagePopups"
            :key="item.id"
            class="damage-popup"
            :class="[item.side, { critical: item.critical, dodge: item.dodge }]"
          >
            {{ item.text }}
          </span>
        </transition-group>
      </div>
      <div class="storyText">
        <div class="storyText-box">
          <el-scrollbar ref="scrollbar" always>
            <p class="fighting" v-if="isFighting" v-text="`${guashaRounds}回合 / 10回合`" />
            <p
              v-for="(item, index) in filteredTexts"
              :key="index"
              v-html="item"
              @click="openEquipmentInfo(openEquipItemInfo)"
            />
          </el-scrollbar>
        </div>
      </div>
      <div class="actions">
        <div class="action">
          <el-button class="item" @click="operate('startFight')" :disabled="isEnd">
            发起战斗
            <span class="shortcutKeys">(Q)</span>
          </el-button>
        </div>
        <div class="action">
          <el-button class="item" @click="operate('harvestPet')" :disabled="isCaptureFailed">
            收服对方
            <span class="shortcutKeys">(E)</span>
          </el-button>
        </div>
        <div class="action">
          <el-button class="item" @click="operate('runAway')" :disabled="isFailedRetreat">
            立马撤退
            <span class="shortcutKeys">(R)</span>
          </el-button>
        </div>
        <div class="action">
          <el-button class="item" @click="operate('explore')" :disabled="player.health <= 0" v-if="isEnd">
            继续探索
            <span class="shortcutKeys">(F)</span>
          </el-button>
        </div>
        <div class="action">
          <el-button class="item" @click="operate('goHome')" v-if="isEnd">
            回家疗伤
            <span class="shortcutKeys">(G)</span>
          </el-button>
        </div>
      </div>
      <div class="combat-controls">
        <div class="control-item">
          <span>战斗速度</span>
          <el-segmented v-model="fightSpeed" :options="speedOptions" size="small" />
        </div>
        <div class="control-item">
          <span>日志显示</span>
          <el-segmented v-model="logFilter" :options="logFilterOptions" size="small" />
        </div>
        <div class="control-item">
          <el-button size="small" @click="togglePause" :disabled="!isFighting">
            {{ isPaused ? '继续战斗' : '暂停战斗' }}
          </el-button>
        </div>
        <div class="control-item">
          <el-button size="small" @click="quickSettleRound" :disabled="isEnd || player.health <= 0">快速结算1回合</el-button>
        </div>
      </div>
      <div class="combat-hud">
        <span>回合: {{ guashaRounds }}/10</span>
        <span>血量: {{ playerHealthPercent.toFixed(0) }}%</span>
        <span>敌方: {{ monsterHealthPercent.toFixed(0) }}%</span>
        <span>演出: {{ battleFxLevel }}</span>
      </div>
    </div>
    <div class="cultivate error" v-else>
      <el-result icon="error" title="缺少对战信息" sub-title="请返回地图重新探索">
        <template #extra>
          <el-button :type="!player.dark ? 'primary' : ''" @click="router.push('/map')">返回地图</el-button>
        </template>
      </el-result>
    </div>
  </div>
</template>

<script setup>
  import { useRouter } from 'vue-router'
  import { computed, ref, watch, onMounted, onUnmounted } from 'vue'
  // 装备
  import equip from '@/plugins/equip'
  import { useMainStore } from '@/plugins/store'
  // 成就
  import achievement from '@/plugins/achievement'
  import {
    maxLv,
    levelNames,
    formatNumberToChineseUnit,
    genre,
    levels,
    gameNotifys,
    smoothScrollToBottom
  } from '@/plugins/game'
  import { ElMessageBox } from 'element-plus'

  const store = useMainStore()
  const router = useRouter()
  // 日志
  const texts = ref([])
  // 是否结束战斗
  const isEnd = ref(false)
  const player = ref(store.player)
  const mapData = ref(store.mapData)
  const mapScroll = ref(store.mapScroll)
  // 野怪信息
  const monster = ref(store.monster)
  const loading = ref(true)
  // 是否胜利
  const victory = ref(false)
  const timerIds = ref([])
  const isFighting = ref(false)
  // 回合数
  const guashaRounds = ref(10)
  // 撤退失败
  const isFailedRetreat = ref(false)
  // 收服失败
  const isCaptureFailed = ref(false)
  const openEquipItemInfo = ref({})
  const scrollbar = ref(null)
  const fightSpeed = ref('x1')
  const speedOptions = [
    { label: 'x1', value: 'x1' },
    { label: 'x2', value: 'x2' },
    { label: 'x4', value: 'x4' }
  ]
  const isPaused = ref(false)
  const logFilter = ref('all')
  const logFilterOptions = [
    { label: '全部', value: 'all' },
    { label: '关键', value: 'key' }
  ]
  const playerCardFx = ref('')
  const monsterCardFx = ref('')
  const isScreenShaking = ref(false)
  const battleTip = ref('准备应战')
  const damagePopups = ref([])

  const playerHealthPercent = computed(() => {
    const maxHealth = Math.max(1, Number(player.value.maxHealth || 1))
    const health = Math.max(0, Number(player.value.health || 0))
    return Math.min(100, Number(((health / maxHealth) * 100).toFixed(2)))
  })

  const monsterHealthPercent = computed(() => {
    const maxHealth = Math.max(1, Number(monster.value.maxHealth || 1))
    const health = Math.max(0, Number(monster.value.health || 0))
    return Math.min(100, Number(((health / maxHealth) * 100).toFixed(2)))
  })

  const monsterPortraitStyle = computed(() => {
    const name = String(monster.value.name || '')
    // 简单 hash：让不同怪物有不同色相
    let hash = 0
    for (let i = 0; i < name.length; i++) hash = (hash * 31 + name.charCodeAt(i)) >>> 0
    const hue = 8 + (hash % 42) // 偏红/金色系
    return {
      '--m-hue': `${hue}`
    }
  })

  const monsterArchetype = computed(() => {
    const name = String(monster.value.name || '')
    if (/龙|蛟|蟒|蛇/.test(name)) return 'serpent'
    if (/狼|虎|豹|犬|狮/.test(name)) return 'beast'
    if (/鬼|魂|灵|尸|魔/.test(name)) return 'spirit'
    return 'fiend'
  })
  const battleFxLevel = computed(() => player.value.battleFxLevel || 'high')
  const enableBattleFx = computed(() => battleFxLevel.value !== 'off')
  const enableShakeFx = computed(() => battleFxLevel.value === 'high')
  const filteredTexts = computed(() => {
    if (logFilter.value === 'all') return texts.value
    return texts.value.filter(item => isKeyLog(item))
  })

  const isKeyLog = message => /击败|获得|突破|失败|暴击|回合结束|收服|背包容量|刷新/.test(message)

  const getFightInterval = () => {
    const zs = player.value.reincarnation * 10
    const base = zs >= 200 ? 100 : 300 - zs
    const speedMap = { x1: 1, x2: 2, x4: 4 }
    const speed = speedMap[fightSpeed.value] || 1
    return Math.max(45, Math.floor(base / speed))
  }

  // 玩家操作(绑定快捷键)
  const operate = oprName => {
    oprName = typeof oprName === 'string' ? oprName : oprName.key
    switch (oprName) {
      // 发起战斗
      case 'q':
      case 'startFight':
        if (!isEnd.value) startFight()
        break
      // 收服对方
      case 'e':
      case 'harvestPet':
        if (!isEnd.value && !isCaptureFailed.value) harvestPet(monster.value)
        break
      // 立马撤退
      case 'r':
      case 'runAway':
        if (!isEnd.value && !isFailedRetreat.value) runAway()
        break
      // 回家疗伤
      case 'g':
      case 'goHome':
        if (isEnd.value) goHome()
        break
      // 继续探索
      case 'f':
      case 'explore':
        if (isEnd.value) router.push('/map')
        return
      default:
        return
    }
  }

  // 回家疗伤
  const goHome = () => {
    mapData.value = { y: 0, x: 0, map: [] }
    router.push('/home')
    mapScroll.value = 0
  }

  // 怪物信息
  const openMonsterInfo = () => {
    const successRate = calculateCaptureRate()
    const newProperties = (100 - successRate) * 0.5
    ElMessageBox.alert('', monster.value.name, {
      center: true,
      message: `<div class="monsterinfo">
      <div class="monsterinfo-box">
        <p>境界: ${player.value.level == 0 ? levelNames(player.value.level + 1) : levelNames(player.value.level)}</p>
        <p>悟性: ${Math.floor(newProperties)}</p>
        <p>气血: ${formatNumberToChineseUnit(monster.value.health)}</p>
        <p>攻击: ${formatNumberToChineseUnit(monster.value.attack)}</p>
        <p>防御: ${formatNumberToChineseUnit(monster.value.defense)}</p>
        <p>闪避率: ${
          monster.value.dodge > 0 ? (monster.value.dodge * 100 > 100 ? 100 : (monster.value.dodge * 100).toFixed(2)) : 0
        }%</p>
        <p>暴击率: ${
          monster.value.critical > 0
            ? monster.value.critical * 100 > 100
              ? 100
              : (monster.value.critical * 100).toFixed(2)
            : 0
        }%</p>
        <p>收服率: ${successRate}%</p>
      </div>
    </div>`,
      confirmButtonText: '知道了',
      dangerouslyUseHTMLString: true
    }).catch(() => {})
  }

  // 开始攻击
  const startFight = () => {
    if (isEnd.value) return
    isEnd.value = true
    victory.value = false
    isPaused.value = false
    const time = getFightInterval()
    const timerId = setInterval(() => {
      if (isPaused.value) return
      fightMonster()
      const element = scrollbar.value?.wrapRef
      const observer = new MutationObserver(() => {
        smoothScrollToBottom(element)
      })
      observer.observe(element, {
        childList: true,
        subtree: true
      })
    }, time)
    timerIds.value.push(timerId)
  }

  // 停止攻击
  const clearFightTimers = () => {
    timerIds.value.forEach(id => {
      clearInterval(id)
    })
    timerIds.value = []
  }

  const stopFight = () => {
    clearFightTimers()
    isEnd.value = true
    isFailedRetreat.value = true
    isCaptureFailed.value = true
    isPaused.value = false
  }

  const restartFightTimer = () => {
    if (!timerIds.value.length || isPaused.value) return
    clearFightTimers()
    isEnd.value = false
    startFight()
  }

  const togglePause = () => {
    isPaused.value = !isPaused.value
    battleTip.value = isPaused.value ? '战斗已暂停' : '战斗继续'
  }

  const quickSettleRound = () => {
    if (isEnd.value || player.value.health <= 0) return
    const prevFx = player.value.battleFxLevel
    player.value.battleFxLevel = 'off'
    fightMonster()
    player.value.battleFxLevel = prevFx
  }

  // 攻击怪物
  const fightMonster = () => {
    isFighting.value = true
    if (monster.value.health <= 0) return
    // 野怪伤害计算
    const monsterAttack = monster.value.attack // 野怪攻击
    const playerDefense = player.value.defense // 玩家防御
    let monsterHarm = Math.max(0, Math.floor(monsterAttack - playerDefense)) // 野怪伤害
    monsterHarm = monsterHarm <= 1 ? 1 : monsterHarm // 伤害小于1时强制破防
    // 玩家伤害计算
    const playerAttack = player.value.attack // 玩家攻击
    const monsterDefense = monster.value.defense // 野怪防御
    let playerHarm = Math.max(0, Math.floor(playerAttack - monsterDefense)) // 玩家伤害基础值
    playerHarm = playerHarm <= 1 ? 1 : playerHarm // 伤害小于1时强制破防
    // 是否暴击
    let isMCritical = false,
      isCritical = false
    // 怪物是否闪避
    const isMHit = Math.random() > player.value.dodge
    // 玩家是否闪避
    const isPHit = Math.random() > monster.value.dodge
    // 检查野怪是否暴击
    if (Math.random() < monster.value.critical) {
      // 野怪暴击，伤害加倍
      monsterHarm *= 2
      // 野怪成功暴击
      isMCritical = true
    }
    // 检查玩家是否暴击
    if (Math.random() < player.value.critical) {
      // 玩家暴击，伤害加倍
      playerHarm *= 1.5
      // 玩家成功暴击
      isCritical = true
    }
    // 怪物没有闪避
    if (isMHit) player.value.health -= monsterHarm
    // 玩家没有闪避
    if (isPHit) monster.value.health -= playerHarm
    triggerCombatFx('player', { isHit: isPHit, damage: playerHarm, isCritical })
    triggerCombatFx('monster', { isHit: isMHit, damage: monsterHarm, isCritical: isMCritical })
    player.value.health = Math.max(0, player.value.health)
    monster.value.health = Math.max(0, monster.value.health)
    if (guashaRounds.value > 1) {
      // 扣除回合数
      guashaRounds.value--
      // 野怪气血小于等于0
      if (monster.value.health <= 0) {
        // 增加击杀数量
        player.value.taskNum++
        // 增加培养丹
        const reincarnation = player.value.reincarnation ? 1 + 1 * player.value.reincarnation : 1
        player.value.props.cultivateDan += reincarnation
        // 发送提示
        texts.value.push(`击败${monster.value.name}后你获得了${reincarnation}颗培养丹`)
        findTreasure(monster.value.name)
        stopFight()
      } else if (player.value.health <= 0) {
        texts.value.push('你因为太弱被击败了。')
        stopFight()
      } else {
        // 玩家
        battleTip.value = isPHit ? `你命中 ${monster.value.name}` : `${monster.value.name} 闪避了你的攻击`
        texts.value.push(
          !isPHit
            ? `你攻击了${monster.value.name}，对方闪避了你的攻击，你未造成伤害，剩余${monster.value.health}气血。`
            : `你攻击了${monster.value.name}，${isCritical ? '触发暴击' : ''}造成了${playerHarm}点伤害，剩余${
                monster.value.health
              }气血。`
        )
        // 野怪
        if (isMHit) battleTip.value = `${monster.value.name} 对你造成了伤害`
        texts.value.push(
          !isMHit
            ? `${monster.value.name}攻击了你，你闪避了对方的攻击，对方未造成伤害。`
            : `${monster.value.name}攻击了你，${isMCritical ? '触发暴击' : ''}造成了${monsterHarm}点伤害`
        )
      }
    } else {
      guashaRounds.value = 10
      battleTip.value = '战斗结束'
      texts.value.push(`回合结束, 你未战胜${monster.value.name}你输了。`)
      stopFight()
    }
  }

  // 逃跑
  const runAway = () => {
    guashaRounds.value--
    if (equip.getRandomInt(0, 1)) {
      isFailedRetreat.value = true
      battleTip.value = '撤退失败'
      texts.value.push('撤退失败，继续战斗。')
    } else {
      guashaRounds.value = 10
      router.push('/map')
      gameNotifys({ title: '提示', message: '你选择了撤退。' })
    }
  }

  const resetCardFx = side => {
    if (side === 'player') playerCardFx.value = ''
    else monsterCardFx.value = ''
  }

  const pushDamagePopup = (side, result) => {
    const id = Date.now() + Math.random()
    damagePopups.value.push({
      id,
      side,
      text: result.isHit ? `-${Math.floor(result.damage)}` : '闪避',
      critical: !!result.isCritical,
      dodge: !result.isHit
    })
    window.setTimeout(() => {
      damagePopups.value = damagePopups.value.filter(item => item.id !== id)
    }, 760)
  }

  const triggerCombatFx = (attacker, result) => {
    if (!enableBattleFx.value) return
    const attackerFx = result.isHit ? 'card-attack' : 'card-attack-miss'
    const defenderFx = result.isHit ? 'card-hit' : 'card-dodge'
    if (attacker === 'player') {
      playerCardFx.value = attackerFx
      monsterCardFx.value = defenderFx
      pushDamagePopup('right', result)
    } else {
      monsterCardFx.value = attackerFx
      playerCardFx.value = defenderFx
      pushDamagePopup('left', result)
    }
    if (result.isCritical && enableShakeFx.value) {
      isScreenShaking.value = true
      window.setTimeout(() => {
        isScreenShaking.value = false
      }, 260)
    }
    window.setTimeout(() => resetCardFx('player'), 240)
    window.setTimeout(() => resetCardFx('monster'), 240)
  }

  // 发现道具
  const findTreasure = () => {
    let equipItem = {}
    let exp = Math.floor(player.value.maxCultivation / 100)
    exp = exp ? exp : 1
    // 如果总背包容量大于装备背包容量
    victory.value = true
    const randomInt = equip.getRandomInt(1, 4)
    // 神兵
    if (randomInt == 1) equipItem = equip.equip_Weapons(player.value.level)
    // 护甲
    else if (randomInt == 2) equipItem = equip.equip_Armors(player.value.level)
    // 灵宝
    else if (randomInt == 3) equipItem = equip.equip_Accessorys(player.value.level)
    // 法器
    else if (randomInt == 4) equipItem = equip.equip_Sutras(player.value.level)
    texts.value.push(
      `你击败${monster.value.name}后，发现了一个宝箱，打开后获得了<span class="el-tag el-tag--${equipItem.quality}">${
        levels[equipItem.quality]
      }${equipItem.name}(${genre[equipItem.type]})</span>`
    )
    openEquipItemInfo.value = equipItem
    // 如果装备背包当前容量大于等于背包总容量
    if (player.value.inventory.length >= player.value.backpackCapacity) {
      texts.value.push(`当前装备背包容量已满, 该装备自动丢弃, 转生可增加背包容量`)
    } else {
      // 玩家获得道具
      player.value.inventory.push(equipItem)
    }
    // 如果没有满级
    if (player.value.level < maxLv) {
      // 增加修为
      // 如果当前境界小于最高境界当前修为大于等于总修为
      if (player.value.level < maxLv) {
        if (player.value.cultivation >= player.value.maxCultivation) {
          // 如果玩家等级大于10并且击杀数低于当前等级
          if (player.value.level > 10 && player.value.level > player.value.taskNum) {
            texts.value.push(
              `当前境界修为已满, 你需要通过击败<span class="textColor">(${player.value.taskNum} / ${player.value.level})</span>个敌人证道突破`
            )
            return
          }
          // 清空已击杀敌人
          player.value.taskNum = 0
          // 增加境界
          player.value.level++
          // 增加点数
          player.value.points += 3
          // 更新气血
          player.value.health = player.value.maxHealth
          // 增加玩家总修为
          player.value.maxCultivation = Math.floor(100 * Math.pow(2, player.value.level))
          texts.value.push(`恭喜你突破了！当前境界：${levelNames(player.value.level)}`)
        } else {
          // 当前修为
          player.value.cultivation += exp
        }
      } else {
        isStop.value = false
        isStart.value = false
        player.value.level = maxLv
        player.value.maxCultivation = Math.floor(100 * Math.pow(2, maxLv))
        texts.value.push('你当前的境界已修炼圆满, 需要转生后才能继续修炼')
      }
    }
  }
  // 发现的装备信息
  const openEquipmentInfo = item => {
    if (!victory.value) return
    ElMessageBox.confirm('', item.name, {
      center: true,
      message: `<div class="monsterinfo">
      <div class="monsterinfo-box">
        <p>类型: ${genre[item.type] ?? '未知'}</p>
        <p>境界: ${levelNames(item.level)}</p>
        <p>品质: ${levels[item.quality] ?? '未知'}</p>
        <p>气血: ${formatNumberToChineseUnit(item.health)}</p>
        <p>攻击: ${formatNumberToChineseUnit(item.attack)}</p>
        <p>防御: ${formatNumberToChineseUnit(item.defense)}</p>
        <p>闪避率: ${(item.dodge * 100).toFixed(2) ?? 0}%</p>
        <p>暴击率: ${(item.critical * 100).toFixed(2) ?? 0}%</p>
      </div>
    </div>`,
      showCancelButton: false,
      confirmButtonText: '确定',
      dangerouslyUseHTMLString: true
    }).catch(() => {})
  }
  // 收服灵宠
  const harvestPet = item => {
    isCaptureFailed.value = true
    // 成功几率
    const successRate = calculateCaptureRate()
    // 是否成功收服
    const isSuccess = successRate >= getRandomInt(1, 100)
    // 如果成功收服
    if (isSuccess) {
      // 总背包容量大于灵宠背包容量就可以收服对方
      if (player.value.backpackCapacity > player.value.pets.length) {
        // 收服后的属性根据收服前的成功率算
        const newProperties = Math.floor((100 - successRate) * 0.5)
        // 攻击
        const attack = Math.floor(getRandomInt(50, 150) * newProperties)
        // 防御
        const defense = Math.floor(getRandomInt(1, 15) * newProperties)
        // 血量
        const health = Math.floor(getRandomInt(100, 500) * newProperties)
        // 闪避
        const dodge = parseFloat(getRandomFloatInRange(0.001, 0.01) * newProperties)
        // 暴击
        const critical = parseFloat(getRandomFloatInRange(0.001, 0.01) * newProperties)
        // 添加到灵宠背包里
        player.value.pets.push({
          id: Date.now(),
          lock: false,
          name: item.name,
          level: 1,
          score: equip.calculateEquipmentScore(dodge, attack, health, critical, defense),
          dodge,
          health,
          attack,
          defense,
          critical,
          // 初始数据
          initial: {
            dodge,
            health,
            attack,
            defense,
            critical,
            rootBone: newProperties
          },
          // 悟性
          rootBone: newProperties,
          // 好感度
          favorability: 0,
          // 转生
          reincarnation: 0
        })
        // 玩家灵宠成就
        const petAchievement = player.value.achievement.pet
        // 完成成就
        const checkAchievement = item => {
          const conditions = item.condition
          return (
            (conditions.health === 0 || conditions.health <= health) &&
            (conditions.attack === 0 || conditions.attack <= attack) &&
            (conditions.defense === 0 || conditions.defense <= defense) &&
            (conditions.dodge === 0 || conditions.dodge <= dodge.toFixed(2)) &&
            (conditions.critical === 0 || conditions.critical <= critical.toFixed(2))
          )
        }
        // 完成成就
        achievement.pet().forEach(item => {
          // 检查成就条件是否达成并且成就尚未完成
          if (checkAchievement(item) && !petAchievement.find(i => i.id === item.id)) {
            // 添加成就
            player.value.achievement.pet.push({ id: item.id })
            // 增加培养丹
            player.value.props.cultivateDan += item.award
            // 发送通知
            gameNotifys({ title: '获得成就提示', message: `恭喜你完成了${item.name}成就` })
          }
        })
        texts.value.push(`收服${item.name}成功`)
      } else {
        texts.value.push(`灵宠背包容量已满, 收服${item.name}失败, 转生可增加灵宠背包容量`)
      }
      // 恢复回合数
      guashaRounds.value = 10
      stopFight()
      // 如果没有收服
    } else {
      isCaptureFailed.value = true
      texts.value.push(`收服${item.name}失败`)
    }
  }
  // 计算收服灵宠成功概率
  const calculateCaptureRate = () => {
    // 基础100%几率
    const baseRate = 100
    // 每升一级减少的基础几率
    const decayFactor = 0.98
    // 根据等级计算实际几率
    let captureRate = baseRate * Math.pow(decayFactor, player.value.level)
    // 确保几率在 0% 到 100% 之间
    captureRate = Math.floor(Math.max(0, Math.min(100, captureRate)))
    return captureRate
  }
  const getRandomInt = (min, max) => {
    min = Math.ceil(min)
    max = Math.floor(max)
    return Math.floor(Math.random() * (max - min + 1)) + min
  }

  const getRandomFloatInRange = (min, max) => {
    return Math.random() * (max - min) + min
  }

  onUnmounted(() => {
    stopFight()
    // 移除键盘监听
    window.removeEventListener('keydown', operate)
  })

  onMounted(() => {
    if (monster.value.name) loading.value = false
    // 兼容旧存档或旧版本地图事件：缺少 maxHealth 时用当前 health 回填
    if (!monster.value.maxHealth) {
      monster.value.maxHealth = Math.max(1, Number(monster.value.health || 1))
    }
    battleTip.value = monster.value.name ? `遭遇 ${monster.value.name}` : '准备应战'
    // 添加键盘监听
    window.addEventListener('keydown', operate)
  })

  watch(
    () => fightSpeed.value,
    () => {
      restartFightTimer()
    }
  )
</script>

<style scoped>
  .battle-stage {
    position: relative;
    display: grid;
    grid-template-columns: 1fr auto 1fr;
    gap: 10px;
    align-items: center;
    margin: 10px 0 14px;
    padding: 12px;
    border-radius: 12px;
    border: 1px solid color-mix(in srgb, var(--el-border-color) 78%, transparent);
    background: color-mix(in srgb, var(--el-fill-color-light) 65%, transparent);
    overflow: hidden;
    box-shadow: inset 0 0 0 1px color-mix(in srgb, var(--el-border-color) 35%, transparent), 0 8px 24px rgba(0, 0, 0, 0.08);
  }

  .battle-stage::before {
    content: '';
    position: absolute;
    inset: -30% -20%;
    pointer-events: none;
    background:
      radial-gradient(circle at 18% 30%, rgba(103, 145, 126, 0.15), transparent 48%),
      radial-gradient(circle at 80% 66%, rgba(117, 136, 183, 0.12), transparent 46%);
    z-index: 0;
  }

  .combat-card {
    border-radius: 10px;
    border: 1px solid color-mix(in srgb, var(--el-border-color-dark) 56%, transparent);
    padding: 8px;
    background: color-mix(in srgb, var(--el-bg-color) 90%, transparent);
    transition: transform 0.2s ease, opacity 0.2s ease, filter 0.2s ease;
    box-shadow: 0 8px 20px rgba(0, 0, 0, 0.08);
    position: relative;
    z-index: 1;
  }

  .card-head {
    display: flex;
    align-items: center;
    gap: 10px;
    margin-bottom: 6px;
  }

  .card-name {
    font-weight: 700;
    margin: 0;
    letter-spacing: 0.3px;
  }

  .monster-portrait {
    width: 44px;
    height: 44px;
    border-radius: 14px;
    border: 1px solid color-mix(in srgb, var(--el-border-color-dark) 58%, transparent);
    box-shadow: 0 10px 22px rgba(0, 0, 0, 0.16);
    position: relative;
    overflow: hidden;
    flex: 0 0 auto;
    background:
      radial-gradient(circle at 30% 30%, hsla(var(--m-hue), 85%, 72%, 0.9), transparent 55%),
      radial-gradient(circle at 75% 70%, hsla(calc(var(--m-hue) + 18), 85%, 62%, 0.55), transparent 52%),
      radial-gradient(circle at 50% 92%, rgba(0, 0, 0, 0.18), transparent 52%);
  }

  .monster-portrait::before {
    content: '';
    position: absolute;
    inset: -30%;
    background: conic-gradient(
      from 90deg,
      transparent,
      hsla(var(--m-hue), 85%, 68%, 0.55),
      transparent 55%,
      hsla(calc(var(--m-hue) + 18), 85%, 62%, 0.35),
      transparent
    );
    filter: blur(1px);
    opacity: 0.7;
    animation: portraitSpin 3.4s linear infinite;
  }

  .monster-portrait::after {
    content: '';
    position: absolute;
    inset: 8px;
    border-radius: 10px;
    border: 1px solid rgba(255, 255, 255, 0.18);
    background: radial-gradient(circle at 40% 30%, rgba(255, 255, 255, 0.45), transparent 55%);
    mix-blend-mode: overlay;
    animation: portraitBreath 2.6s ease-in-out infinite;
  }

  .monster-body-wrap {
    position: relative;
    margin: 4px 0 8px;
    padding: 8px 0;
    border-radius: 12px;
    border: 1px dashed color-mix(in srgb, var(--el-border-color) 55%, transparent);
    background: color-mix(in srgb, var(--el-fill-color-light) 72%, transparent);
    overflow: hidden;
  }

  .monster-body {
    --body-size: 56px;
    width: var(--body-size);
    height: calc(var(--body-size) * 1.15);
    margin: 0 auto;
    position: relative;
    animation: bodyIdle 2.4s ease-in-out infinite;
  }

  .monster-core {
    position: absolute;
    inset: 10px 8px 12px;
    border-radius: 40% 45% 42% 48%;
    background:
      radial-gradient(circle at 30% 28%, rgba(255, 255, 255, 0.88), transparent 52%),
      radial-gradient(circle at 76% 72%, hsla(calc(var(--m-hue) + 12), 82%, 62%, 0.5), transparent 54%),
      radial-gradient(circle at 50% 88%, rgba(0, 0, 0, 0.2), transparent 56%),
      hsla(var(--m-hue), 78%, 62%, 0.95);
    box-shadow: 0 8px 18px rgba(0, 0, 0, 0.2);
  }

  .monster-core::before,
  .monster-core::after {
    content: '';
    position: absolute;
    top: 18%;
    width: 7px;
    height: 7px;
    border-radius: 50%;
    background: #1f1212;
    box-shadow: 0 0 6px rgba(255, 255, 255, 0.35);
  }

  .monster-core::before {
    left: 28%;
  }

  .monster-core::after {
    right: 28%;
  }

  .monster-limb {
    position: absolute;
    width: 18px;
    height: 18px;
    border-radius: 40% 60% 50% 50%;
    background: hsla(calc(var(--m-hue) + 6), 76%, 54%, 0.9);
    box-shadow: inset 0 1px 2px rgba(255, 255, 255, 0.25);
  }

  .limb-a {
    left: -3px;
    top: 34%;
    transform: rotate(-26deg);
  }

  .limb-b {
    right: -3px;
    top: 34%;
    transform: rotate(26deg);
  }

  .limb-c {
    left: 50%;
    bottom: -2px;
    transform: translateX(-50%) rotate(90deg);
    width: 20px;
    height: 12px;
  }

  .monster-body--beast .monster-core {
    border-radius: 42% 42% 36% 36%;
  }

  .monster-body--beast .limb-a,
  .monster-body--beast .limb-b {
    width: 14px;
    height: 24px;
    border-radius: 50%;
    top: 44%;
  }

  .monster-body--serpent .monster-core {
    inset: 6px 16px 8px;
    border-radius: 48% 48% 40% 40%;
  }

  .monster-body--serpent .limb-a,
  .monster-body--serpent .limb-b {
    display: none;
  }

  .monster-body--serpent .limb-c {
    width: 36px;
    height: 18px;
    border-radius: 60% 40% 60% 40%;
    bottom: 0;
    transform: translateX(-50%) rotate(22deg);
  }

  .monster-body--spirit .monster-core {
    border-radius: 50% 50% 36% 36%;
    filter: saturate(0.85) brightness(1.05);
  }

  .monster-body--spirit .monster-limb {
    opacity: 0.6;
    filter: blur(0.4px);
  }

  .monster-body--fiend .monster-core {
    border-radius: 38% 46% 44% 44%;
  }

  @keyframes bodyIdle {
    0%,
    100% {
      transform: translateY(0);
    }
    50% {
      transform: translateY(-4px);
    }
  }

  @keyframes portraitSpin {
    from {
      transform: rotate(0deg);
    }
    to {
      transform: rotate(360deg);
    }
  }

  @keyframes portraitBreath {
    0%,
    100% {
      transform: translateY(0);
      opacity: 0.75;
    }
    50% {
      transform: translateY(-2px);
      opacity: 0.95;
    }
  }

  .card-hp {
    margin-top: 4px;
    font-size: 12px;
    opacity: 0.9;
  }

  .battle-center .vs {
    font-size: 20px;
    font-weight: 700;
    letter-spacing: 1px;
    background: linear-gradient(180deg, #f7e7b2, #d3a65f);
    -webkit-background-clip: text;
    color: transparent;
  }

  .battle-tip {
    font-size: 12px;
    color: var(--el-color-info);
    margin-top: 4px;
  }

  .player-side.card-attack {
    animation: attackLeft 0.24s ease;
  }

  .monster-side.card-attack {
    animation: attackRight 0.24s ease;
  }

  .player-side.card-attack-miss {
    animation: attackLeftMiss 0.24s ease;
  }

  .monster-side.card-attack-miss {
    animation: attackRightMiss 0.24s ease;
  }

  .card-hit {
    animation: cardHit 0.24s ease;
  }

  .card-dodge {
    animation: cardDodge 0.26s ease;
  }

  .damage-layer {
    position: absolute;
    inset: 0;
    pointer-events: none;
  }

  .damage-popup {
    position: absolute;
    top: 46%;
    font-size: 20px;
    font-weight: 700;
    color: #ff5f56;
    text-shadow: 0 3px 10px rgba(0, 0, 0, 0.24);
  }

  .damage-popup.left {
    left: 22%;
  }

  .damage-popup.right {
    right: 22%;
  }

  .damage-popup.critical {
    color: #ffd44f;
    font-size: 24px;
  }

  .damage-popup.dodge {
    color: var(--el-color-info);
    font-size: 15px;
  }

  .damage-float-enter-active,
  .damage-float-leave-active {
    transition: all 0.7s ease;
  }

  .damage-float-enter-from,
  .damage-float-leave-to {
    opacity: 0;
    transform: translateY(0) scale(0.85);
  }

  .damage-float-enter-to,
  .damage-float-leave-from {
    opacity: 1;
    transform: translateY(-36px) scale(1.08);
  }

  .screen-shake {
    animation: screenShake 0.26s linear;
  }

  .actions .action {
    width: calc(33.333% - 10px);
    margin: 5px;
  }

  .combat-controls {
    margin-top: 10px;
    display: flex;
    justify-content: center;
    flex-wrap: wrap;
    gap: 10px;
  }

  .control-item {
    display: flex;
    align-items: center;
    gap: 8px;
  }

  .combat-hud {
    margin-top: 8px;
    display: flex;
    justify-content: center;
    gap: 12px;
    flex-wrap: wrap;
    font-size: 12px;
    color: var(--el-color-info);
  }

  .combat-hud span {
    padding: 4px 10px;
    border-radius: 999px;
    background: color-mix(in srgb, var(--el-fill-color-light) 78%, transparent);
    border: 1px solid color-mix(in srgb, var(--el-border-color) 65%, transparent);
  }

  .storyText {
    margin-top: 10px;
  }

  .storyText-box {
    border-radius: 12px;
    padding: 10px 10px 10px 0;
    border: 1px solid color-mix(in srgb, var(--el-border-color) 70%, transparent);
    background: color-mix(in srgb, var(--el-bg-color) 92%, transparent);
    box-shadow: 0 6px 18px rgba(0, 0, 0, 0.06);
  }

  .storyText-box :deep(.el-scrollbar__view) {
    padding: 6px 10px;
    display: flex;
    flex-direction: column;
    gap: 8px;
  }

  .storyText-box :deep(.el-scrollbar__view p) {
    margin: 0;
    padding: 10px 12px;
    border-radius: 10px;
    border: 1px solid color-mix(in srgb, var(--el-border-color) 65%, transparent);
    background: color-mix(in srgb, var(--el-fill-color-light) 78%, transparent);
    font-size: 13px;
    line-height: 1.55;
    color: var(--el-text-color-regular);
  }

  .storyText-box :deep(.el-scrollbar__view p.fighting) {
    font-weight: 700;
    letter-spacing: 0.4px;
    background: color-mix(in srgb, var(--el-color-warning-light-9) 70%, transparent);
    border-color: color-mix(in srgb, var(--el-color-warning-light-5) 45%, transparent);
  }

  .actions :deep(.el-button),
  .combat-controls :deep(.el-button) {
    border-radius: 10px;
    border: 1px solid color-mix(in srgb, var(--el-border-color-dark) 58%, transparent);
    background: linear-gradient(180deg, color-mix(in srgb, var(--el-fill-color-light) 92%, #fff 8%), color-mix(in srgb, var(--el-fill-color) 94%, #fff 6%));
    box-shadow: 0 4px 12px rgba(0, 0, 0, 0.08);
  }

  .shortcutKeys {
    color: rgba(169, 169, 169, 0.4);
    margin-left: 2px;
  }

  .cultivate.error {
    display: flex;
    align-items: center;
    justify-content: center;
    min-height: 770px;
  }

  @media only screen and (max-width: 768px) {
    .battle-stage {
      grid-template-columns: 1fr;
      gap: 8px;
    }

    .battle-center {
      order: -1;
    }

    .shortcutKeys {
      display: none;
    }
  }

  @keyframes attackLeft {
    0%,
    100% {
      transform: translateX(0);
    }
    45% {
      transform: translateX(14px);
    }
  }

  @keyframes attackRight {
    0%,
    100% {
      transform: translateX(0);
    }
    45% {
      transform: translateX(-14px);
    }
  }

  @keyframes attackLeftMiss {
    0%,
    100% {
      transform: translateX(0);
    }
    45% {
      transform: translateX(10px);
      filter: brightness(1.08);
    }
  }

  @keyframes attackRightMiss {
    0%,
    100% {
      transform: translateX(0);
    }
    45% {
      transform: translateX(-10px);
      filter: brightness(1.08);
    }
  }

  @keyframes cardHit {
    0% {
      transform: translateX(0);
    }
    35% {
      transform: translateX(-4px);
      filter: brightness(1.16);
    }
    65% {
      transform: translateX(4px);
      filter: brightness(0.92);
    }
    100% {
      transform: translateX(0);
    }
  }

  @keyframes cardDodge {
    0% {
      opacity: 1;
      transform: translateY(0);
    }
    45% {
      opacity: 0.48;
      transform: translateY(-4px);
    }
    100% {
      opacity: 1;
      transform: translateY(0);
    }
  }

  @keyframes screenShake {
    0%,
    100% {
      transform: translateX(0);
    }
    20% {
      transform: translateX(-4px);
    }
    40% {
      transform: translateX(4px);
    }
    60% {
      transform: translateX(-3px);
    }
    80% {
      transform: translateX(3px);
    }
  }
</style>

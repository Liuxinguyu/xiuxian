<template>
  <div class="cultivate">
    <div class="boss">
      <div class="boss-box">
        <span class="el-tag el-tag--warning" @click="openBossInfo">{{ store.boss.name }}</span>
        <el-alert class="desc" :title="store.boss.desc" :closable="false" type="error" />
      </div>
    </div>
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
        <div class="vs">BOSS</div>
        <div class="battle-tip">{{ battleTip }}</div>
      </div>
      <div class="combat-card monster-side" :class="bossCardFx">
        <div class="card-name">{{ store.boss.name }}</div>
        <el-progress :percentage="bossHealthPercent" :stroke-width="14" :show-text="false" status="exception" />
        <div class="card-hp">
          {{ formatNumberToChineseUnit(Math.max(0, store.boss.health)) }} /
          {{ formatNumberToChineseUnit(Math.max(1, store.boss.maxhealth || 1)) }}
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
          <p class="fighting" v-if="isFighting" v-text="`${guashaRounds}回合 / 50回合`" />
          <p v-for="(item, index) in filteredTexts" :key="index" v-html="item" @click="openEquipmentInfo(equipmentInfo)" />
        </el-scrollbar>
      </div>
    </div>
    <div class="actions">
      <el-button @click="startFightBoss" :disabled="isEnd">发起战斗</el-button>
      <el-button @click="router.push('/home')">回家疗伤</el-button>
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
      <span>回合: {{ guashaRounds }}/50</span>
      <span>血量: {{ playerHealthPercent.toFixed(0) }}%</span>
      <span>BOSS: {{ bossHealthPercent.toFixed(0) }}%</span>
      <span>演出: {{ battleFxLevel }}</span>
    </div>
  </div>
</template>

<script setup>
  import boss from '@/plugins/boss'
  import { useRouter } from 'vue-router'
  import { computed, ref, watch, onUnmounted, onMounted } from 'vue'
  import { useMainStore } from '@/plugins/store'
  import { ElMessageBox } from 'element-plus'
  import { maxLv, levelNames, formatNumberToChineseUnit, genre, levels, smoothScrollToBottom } from '@/plugins/game'

  const router = useRouter()
  const store = useMainStore()
  const isEnd = ref(false)
  const texts = ref([])
  const player = ref(store.player)
  const timerIds = ref([])
  const currency = ref(boss.getRandomInt(1, 10))
  const isFighting = ref(false)
  const startFight = ref(false)
  const isequipment = ref(false)
  const guashaRounds = ref(50)
  const equipmentInfo = ref({})
  const scrollbar = ref(null)
  const playerCardFx = ref('')
  const bossCardFx = ref('')
  const isScreenShaking = ref(false)
  const battleTip = ref('准备迎战世界BOSS')
  const damagePopups = ref([])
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

  const playerHealthPercent = computed(() => {
    const maxHealth = Math.max(1, Number(player.value.maxHealth || 1))
    const health = Math.max(0, Number(player.value.health || 0))
    return Math.min(100, Number(((health / maxHealth) * 100).toFixed(2)))
  })

  const bossHealthPercent = computed(() => {
    const maxHealth = Math.max(1, Number(store.boss.maxhealth || 1))
    const health = Math.max(0, Number(store.boss.health || 0))
    return Math.min(100, Number(((health / maxHealth) * 100).toFixed(2)))
  })
  const battleFxLevel = computed(() => player.value.battleFxLevel || 'high')
  const enableBattleFx = computed(() => battleFxLevel.value !== 'off')
  const enableShakeFx = computed(() => battleFxLevel.value === 'high')
  const filteredTexts = computed(() => {
    if (logFilter.value === 'all') return texts.value
    return texts.value.filter(item => isKeyLog(item))
  })

  const isKeyLog = message => /击败|获得|失败|暴击|回合结束|刷新|未达到/.test(message)

  const getFightInterval = () => {
    const zs = player.value.reincarnation * 10
    const base = zs >= 200 ? 100 : 300 - zs
    const speedMap = { x1: 1, x2: 2, x4: 4 }
    const speed = speedMap[fightSpeed.value] || 1
    return Math.max(45, Math.floor(base / speed))
  }

  // 开始攻击
  const startFightBoss = () => {
    if (isEnd.value) return
    isEnd.value = true
    isPaused.value = false
    const time = getFightInterval()
    const timerId = setInterval(() => {
      if (isPaused.value) return
      fightBoss()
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
  const stopFightBoss = () => {
    timerIds.value.forEach(id => clearInterval(id))
    timerIds.value = []
    isPaused.value = false
  }

  const restartFightTimer = () => {
    if (!timerIds.value.length || isPaused.value) return
    timerIds.value.forEach(id => clearInterval(id))
    timerIds.value = []
    isEnd.value = false
    startFightBoss()
  }

  const togglePause = () => {
    isPaused.value = !isPaused.value
    battleTip.value = isPaused.value ? '战斗已暂停' : '战斗继续'
  }

  const quickSettleRound = () => {
    if (isEnd.value || player.value.health <= 0) return
    const prevFx = player.value.battleFxLevel
    player.value.battleFxLevel = 'off'
    fightBoss()
    player.value.battleFxLevel = prevFx
  }

  // boss信息
  const openBossInfo = () => {
    const info = store.boss
    ElMessageBox.confirm('', info.name, {
      center: true,
      message: `<div class="monsterinfo">
      <div class="monsterinfo-box">
      <p>境界: ${levelNames(info.level)}</p>
      <p>气血: ${formatNumberToChineseUnit(info.health)}</p>
      <p>攻击: ${formatNumberToChineseUnit(info.attack)}</p>
      <p>防御: ${formatNumberToChineseUnit(info.defense)}</p>
      <p>闪避率: ${info.dodge > 0 ? (info.dodge * 100 > 100 ? 100 : (info.dodge * 100).toFixed(2)) : 0}%</p>
      <p>暴击率: ${info.critical > 0 ? (info.critical * 100 > 100 ? 100 : (info.critical * 100).toFixed(2)) : 0}%</p>
      <p>鸿蒙石掉落: ${currency.value}块</p>
      <p>神装掉落率: 100%</p>
      </div>
    </div>`,
      showCancelButton: false,
      confirmButtonText: '知道了',
      dangerouslyUseHTMLString: true
    }).catch(() => {})
  }

  // 攻击世界boss
  const fightBoss = () => {
    if (player.value.level < maxLv) {
      isEnd.value = true
      stopFightBoss()
      texts.value.push(`你的境界尚未达到${levelNames(maxLv)}, ${store.boss.name}对于你的挑战不屑一顾`)
      return
    }
    if (store.boss.health <= 0 || !store.boss.health) {
      battleTip.value = 'BOSS未刷新'
      texts.value.push('BOSS刷新时间还未到')
      return
    }
    isFighting.value = true
    // boss伤害计算
    const monsterAttack = store.boss.attack // boss攻击
    const playerDefense = player.value.defense // 玩家防御
    let monsterHarm = Math.max(0, Math.floor(monsterAttack - playerDefense)) // boss伤害
    monsterHarm = monsterHarm <= 1 ? 1 : monsterHarm // 伤害小于1时强制破防
    // 玩家伤害计算
    const playerAttack = player.value.attack // 玩家攻击
    const monsterDefense = store.boss.defense // boss防御
    let playerHarm = Math.max(0, Math.floor(playerAttack - monsterDefense)) // 玩家伤害基础值
    playerHarm = playerHarm <= 1 ? 1 : playerHarm // 伤害小于1时强制破防
    // 是否暴击
    let isMCritical = false,
      isCritical = false
    // 玩家是否闪避
    const isPlayerHit = Math.random() > store.boss.dodge
    // boss是否闪避
    const isBHit = Math.random() > player.value.dodge
    // 检查boss是否暴击
    if (Math.random() < store.boss.critical) {
      // boss暴击，伤害加倍
      monsterHarm *= 2
      // boss成功暴击
      isMCritical = true
    }
    // 检查玩家是否暴击
    if (Math.random() < player.value.critical) {
      // 玩家暴击，伤害加倍
      playerHarm *= 1.5
      // 玩家成功暴击
      isCritical = true
    }
    // 如果玩家没有闪避，扣除玩家气血
    if (isBHit) player.value.health -= monsterHarm
    // 如果boss没有闪避，扣除boss气血
    if (isPlayerHit) store.boss.health -= playerHarm
    triggerCombatFx('player', { isHit: isPlayerHit, damage: playerHarm, isCritical })
    triggerCombatFx('boss', { isHit: isBHit, damage: monsterHarm, isCritical: isMCritical })
    player.value.health = Math.max(0, player.value.health)
    store.boss.health = Math.max(0, store.boss.health)
    if (guashaRounds.value > 1) {
      // 扣除回合数
      guashaRounds.value--
      // boss气血小于等于0
      if (store.boss.health <= 0) {
        const equipItem = boss.boss_Equip(maxLv)
        isequipment.value = true
        equipmentInfo.value = equipItem
        texts.value.push(
          `你击败${store.boss.name}后，获得了<span class="el-tag el-tag--${equipItem.quality}">${
            levels[equipItem.quality]
          }${equipItem.name}(${genre[equipItem.type]})</span>`
        )
        // 如果装备背包当前容量大于等于背包总容量
        if (player.value.inventory.length >= player.value.backpackCapacity)
          texts.value.push(`当前装备背包容量已满, 该装备自动丢弃, 转生可增加背包容量`)
        // 玩家获得道具
        else player.value.inventory.push(equipItem)
        // 增加悟性丹
        player.value.props.rootBone += 1
        // 获得悟性丹通知
        texts.value.push('你获得了1颗悟性丹')
        // 增加鸿蒙石
        player.value.props.currency += currency.value
        // 获得鸿蒙石通知
        texts.value.push(`你获得了${currency.value}块鸿蒙石`)
        // 修改按钮状态
        isEnd.value = true
        // 修改boss状态
        store.boss.time = Math.floor(Date.now() / 1000)
        store.boss.health = 0
        store.boss.conquer = true
        stopFightBoss()
      } else if (player.value.health <= 0) {
        isEnd.value = true
        battleTip.value = '你被击败了'
        // 恢复boss血量
        store.boss.health = store.boss.maxhealth
        texts.value.push('你因为太弱被击败了。')
        texts.value.push(`${store.boss.text}`)
        stopFightBoss()
        guashaRounds.value = 50
      } else {
        battleTip.value = isPlayerHit ? `你命中 ${store.boss.name}` : `${store.boss.name} 闪避了你的攻击`
        texts.value.push(
          isPlayerHit
            ? `你攻击了${store.boss.name}，${isCritical ? '触发暴击' : ''}造成了${playerHarm}点伤害，剩余${
                store.boss.health
              }气血。`
            : `你攻击了${store.boss.name}，对方闪避了你的攻击，你未造成伤害，剩余${store.boss.health}气血。 `
        )
        texts.value.push(
          isBHit
            ? `${store.boss.name}攻击了你，${isMCritical ? '触发暴击' : ''}造成了${monsterHarm}点伤害`
            : `${store.boss.name}攻击了你，你闪避了对方的攻击，对方未造成伤害，你剩余${player.value.health}气血。 `
        )
      }
    } else {
      // 恢复默认回合数
      guashaRounds.value = 50
      battleTip.value = '回合结束'
      stopFightBoss()
      // 恢复boss血量
      store.boss.health = store.boss.maxhealth
      texts.value.push(`回合结束, 你未战胜${store.boss.name}你输了。`)
      texts.value.push(`${store.boss.text}`)
    }
  }

  const resetCardFx = side => {
    if (side === 'player') playerCardFx.value = ''
    else bossCardFx.value = ''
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
      bossCardFx.value = defenderFx
      pushDamagePopup('right', result)
    } else {
      bossCardFx.value = attackerFx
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
    window.setTimeout(() => resetCardFx('boss'), 240)
  }

  const openEquipmentInfo = item => {
    if (!isequipment.value) return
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
      showClose: false,
      closeOnClickModal: false,
      closeOnPressEscape: false,
      dangerouslyUseHTMLString: true,
      showCancelButton: false,
      confirmButtonText: '知道了'
    })
      .then(() => {
        router.push('/home')
      })
      .catch(() => {
        router.push('/home')
      })
  }

  // 世界BOSS
  const assaultBoss = () => {
    // boss生成的时间
    const time = getMinuteDifference(store.boss.time)
    // boss难度根据玩家最高等级 + 转生次数
    const bossLv = maxLv * player.value.reincarnation + maxLv
    // 检查boss的血量和时间
    if (store.boss.health > 0) {
      // 如果boss还有血量，允许玩家挑战
      if (time >= 5) {
        // boss没有血量但时间大于等于5分钟，重新生成boss
        store.boss = boss.drawPrize(bossLv)
      }
      // 如果boss没有血量
    } else {
      if (time >= 5 || store.boss.time == 0) {
        // boss没有血量但时间大于等于5分钟，重新生成boss
        store.boss = boss.drawPrize(bossLv)
      } else {
        isEnd.value = true
        texts.value.push('BOSS还未刷新，请等待5分钟后再次挑战')
        return
      }
    }
    //更新回合数
    guashaRounds.value = 50
  }

  // 计算当前时间和指定时间相差多少分钟
  const getMinuteDifference = specifiedTimestamp => {
    // 获取当前时间戳（秒数）
    const currentTimestamp = Math.floor(Date.now() / 1000)
    specifiedTimestamp = specifiedTimestamp == 0 ? currentTimestamp : specifiedTimestamp
    // 计算时间差（分钟数）
    const timeDifferenceInSeconds = Math.abs(currentTimestamp - specifiedTimestamp)
    const timeDifferenceInMinutes = Math.floor(timeDifferenceInSeconds / 60)
    return timeDifferenceInMinutes
  }

  onMounted(() => {
    assaultBoss()
    battleTip.value = store.boss.health > 0 ? `遭遇 ${store.boss.name}` : '等待BOSS刷新'
  })

  onUnmounted(() => {
    stopFightBoss()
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
      radial-gradient(circle at 18% 30%, rgba(129, 106, 69, 0.16), transparent 48%),
      radial-gradient(circle at 80% 66%, rgba(183, 117, 117, 0.11), transparent 46%);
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

  .card-name {
    font-weight: 600;
    margin-bottom: 5px;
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
    background: linear-gradient(180deg, #ffdcb8, #dd8468);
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

  .boss-box .desc {
    margin: 10px 0;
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
    background: color-mix(in srgb, var(--el-color-danger-light-9) 62%, transparent);
    border-color: color-mix(in srgb, var(--el-color-danger-light-5) 45%, transparent);
  }

  .actions :deep(.el-button),
  .combat-controls :deep(.el-button) {
    border-radius: 10px;
    border: 1px solid color-mix(in srgb, var(--el-border-color-dark) 58%, transparent);
    background: linear-gradient(180deg, color-mix(in srgb, var(--el-fill-color-light) 92%, #fff 8%), color-mix(in srgb, var(--el-fill-color) 94%, #fff 6%));
    box-shadow: 0 4px 12px rgba(0, 0, 0, 0.08);
  }

  @media only screen and (max-width: 768px) {
    .battle-stage {
      grid-template-columns: 1fr;
      gap: 8px;
    }

    .battle-center {
      order: -1;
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

<template>
  <el-tag :disable-transitions="true" :class="[customTypeClass, qualityFxClass]">
    <slot></slot>
  </el-tag>
</template>

<script setup>
  import { computed } from 'vue'

  const props = defineProps({
    type: {
      type: String,
      default: 'info'
    }
  })

  const customTypeClass = computed(() => {
    if (props.type === 'pink') return 'el-tag--pink'
    else if (props.type === 'purple') return 'el-tag--purple'
    else return `el-tag--${props.type}`
  })

  const qualityFxClass = computed(() => {
    if (props.type === 'pink') return 'quality-shine quality-shine--pink'
    if (props.type === 'warning') return 'quality-shine quality-shine--gold'
    return ''
  })
</script>

<style scoped>
  :deep(.quality-shine) {
    position: relative;
    overflow: hidden;
    transition: transform 0.24s ease, box-shadow 0.24s ease;
    will-change: transform, box-shadow;
  }

  :deep(.quality-shine::before) {
    content: '';
    position: absolute;
    top: -30%;
    left: -160%;
    width: 85%;
    height: 180%;
    transform: rotate(20deg);
    opacity: 0.7;
    filter: blur(0.6px);
    animation: shineSweep 2.6s ease-in-out infinite;
    pointer-events: none;
  }

  :deep(.quality-shine--gold::before) {
    background: linear-gradient(
      90deg,
      rgba(255, 219, 132, 0) 0%,
      rgba(255, 223, 120, 0.95) 50%,
      rgba(255, 219, 132, 0) 100%
    );
  }

  :deep(.quality-shine--pink::before) {
    background: linear-gradient(
      90deg,
      rgba(245, 153, 217, 0) 0%,
      rgba(231, 150, 255, 0.95) 50%,
      rgba(245, 153, 217, 0) 100%
    );
  }

  :deep(.quality-shine:hover) {
    transform: scale(1.045);
    box-shadow: 0 4px 12px rgba(0, 0, 0, 0.18);
    animation: tagBreath 1.8s ease-in-out infinite;
  }

  @keyframes shineSweep {
    0% {
      left: -160%;
      opacity: 0;
    }
    20% {
      opacity: 0.85;
    }
    48% {
      opacity: 0.95;
    }
    80% {
      opacity: 0.2;
    }
    100% {
      left: 160%;
      opacity: 0;
    }
  }

  @keyframes tagBreath {
    0%,
    100% {
      transform: scale(1.04);
    }
    50% {
      transform: scale(1.065);
    }
  }
</style>

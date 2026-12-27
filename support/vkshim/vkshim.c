// Vulkan 드라이버(ICD) 앞에 두는 중계 라이브러리. 드라이버에 없는 VK_EXT_transform_feedback을 있는 것처럼 알린다.
// Wine의 vkd3d는 이 확장이 없으면 D3D12의 스트림 출력 통계 쿼리 힙을 거부하고, 엘든링은 그러면 DirectX 12 초기화를 포기하다 죽는다.
// 통계는 occlusion 쿼리로 대신하므로 값은 의미가 없고, 스트림 출력 자체는 아무 일도 하지 않는다.
// 진짜 드라이버의 경로는 TEQUILA_VK_DRIVER로 받는다.
// TEQUILA_VK_FPS=1이면 5초마다 프레임 요약을 로그에 적는다 (화면에는 아무것도 띄우지 않는다).
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>

typedef void (*PFN)(void);
typedef struct Base { int32_t sType; struct Base *pNext; } Base;
typedef struct { char name[256]; uint32_t version; } ExtensionProperties;
typedef struct { int32_t sType; void *pNext; uint32_t transformFeedback, geometryStreams; } TFFeatures;
typedef struct {
  int32_t sType; void *pNext; uint32_t streams, buffers; uint64_t bufferSize;
  uint32_t streamDataSize, dataSize, dataStride, queries, linesTriangles, streamSelect, draw;
} TFProperties;
typedef struct {
  int32_t sType; void *pNext; uint32_t flags, queueCount; const void *queues; uint32_t layerCount; const char *const *layers;
  uint32_t extensionCount; const char *const *extensions; const void *features;
} DeviceCreateInfo;
typedef struct { int32_t sType; const void *pNext; uint32_t flags, queryType, queryCount, statistics; } QueryPoolCreateInfo;

enum { S_TF_FEATURES = 1000028000, S_TF_PROPERTIES = 1000028001, QUERY_TF_STREAM = 1000028004, QUERY_OCCLUSION = 0, INCOMPLETE = 5 };
static const char TF[] = "VK_EXT_transform_feedback";

static PFN (*real_gipa)(void *, const char *);
static PFN (*real_gpdpa)(void *, const char *);
static int32_t (*real_negotiate)(uint32_t *);
static PFN (*real_gdpa)(void *, const char *);
static int32_t (*real_enum_ext)(void *, const char *, uint32_t *, ExtensionProperties *);
static void (*real_features2)(void *, void *);
static void (*real_properties2)(void *, void *);
static int32_t (*real_create_device)(void *, const DeviceCreateInfo *, const void *, void **);
static int32_t (*real_create_query_pool)(void *, const QueryPoolCreateInfo *, const void *, uint64_t *);
static void (*real_begin_query)(void *, uint64_t, uint32_t, uint32_t);
static void (*real_end_query)(void *, uint64_t, uint32_t);

static void load(void) {
  if (real_gipa) return;
  const char *path = getenv("TEQUILA_VK_DRIVER");
  void *lib = path ? dlopen(path, RTLD_NOW | RTLD_LOCAL) : NULL;
  if (!lib) { fprintf(stderr, "tequila-vkshim: 드라이버를 열지 못했습니다: %s\n", path ? dlerror() : "TEQUILA_VK_DRIVER 없음"); return; }
  real_negotiate = (void *)dlsym(lib, "vk_icdNegotiateLoaderICDInterfaceVersion");
  real_gpdpa = (void *)dlsym(lib, "vk_icdGetPhysicalDeviceProcAddr");
  real_gipa = (void *)dlsym(lib, "vk_icdGetInstanceProcAddr");
}

static int32_t enum_ext(void *pd, const char *layer, uint32_t *count, ExtensionProperties *out) {
  uint32_t n = 0;
  int32_t r = real_enum_ext(pd, layer, &n, NULL);
  if (r || layer) return r ? r : real_enum_ext(pd, layer, count, out);
  ExtensionProperties *all = calloc(n + 1, sizeof *all);
  r = real_enum_ext(pd, NULL, &n, all);
  if (r) { free(all); return r; }
  int have = 0;
  for (uint32_t i = 0; i < n; i++) have |= !strcmp(all[i].name, TF);
  if (!have) { strcpy(all[n].name, TF); all[n].version = 1; n++; }
  if (!out) { *count = n; free(all); return 0; }
  uint32_t m = *count < n ? *count : n;
  memcpy(out, all, m * sizeof *all);
  *count = m;
  free(all);
  return m < n ? INCOMPLETE : 0;
}

static void features2(void *pd, void *f) {
  real_features2(pd, f);
  for (Base *b = f; b; b = b->pNext)
    if (b->sType == S_TF_FEATURES) { ((TFFeatures *)b)->transformFeedback = 1; ((TFFeatures *)b)->geometryStreams = 1; }
}

static void properties2(void *pd, void *p) {
  real_properties2(pd, p);
  for (Base *b = p; b; b = b->pNext)
    if (b->sType == S_TF_PROPERTIES) {
      TFProperties *t = (TFProperties *)b;
      t->streams = 4; t->buffers = 4; t->bufferSize = UINT32_MAX;
      t->streamDataSize = 512; t->dataSize = 512; t->dataStride = 2048;
      t->queries = 1; t->linesTriangles = 0; t->streamSelect = 0; t->draw = 0;
    }
}

static int32_t create_device(void *pd, const DeviceCreateInfo *info, const void *alloc, void **device) {
  DeviceCreateInfo mine = *info;
  const char **names = calloc(info->extensionCount + 1, sizeof *names);
  mine.extensionCount = 0;
  for (uint32_t i = 0; i < info->extensionCount; i++)
    if (strcmp(info->extensions[i], TF)) names[mine.extensionCount++] = info->extensions[i];
  mine.extensions = names;
  // 드라이버가 모르는 구조체는 빼고 부른 뒤 되돌린다
  Base **link = (Base **)&mine.pNext, **cut = NULL, *removed = NULL;
  for (; *link; link = &(*link)->pNext)
    if ((*link)->sType == S_TF_FEATURES) { cut = link; removed = *link; *link = removed->pNext; break; }
  int32_t r = real_create_device(pd, &mine, alloc, device);
  if (cut) *cut = removed;
  free(names);
  return r;
}

static int32_t create_query_pool(void *d, const QueryPoolCreateInfo *info, const void *alloc, uint64_t *pool) {
  QueryPoolCreateInfo mine = *info;
  if (mine.queryType == QUERY_TF_STREAM) mine.queryType = QUERY_OCCLUSION;
  return real_create_query_pool(d, &mine, alloc, pool);
}

static void begin_query_indexed(void *cb, uint64_t pool, uint32_t query, uint32_t flags, uint32_t index) { real_begin_query(cb, pool, query, flags); }
static void end_query_indexed(void *cb, uint64_t pool, uint32_t query, uint32_t index) { real_end_query(cb, pool, query); }
static void nothing(void) {}

static int32_t (*real_present)(void *, const void *);
static int32_t present(void *queue, const void *info) {
  static uint64_t start, last, worst;
  static uint32_t frames, slow;
  uint64_t now = clock_gettime_nsec_np(CLOCK_UPTIME_RAW), gap = last ? now - last : 0;
  last = now;
  if (!start) start = now;
  frames++;
  if (gap > worst) worst = gap;
  if (gap > 50000000) slow++;
  if (now - start >= 5000000000ull) {
    fprintf(stderr, "tequila-fps: %.1f fps, 가장 긴 프레임 %.0f ms, 50 ms 넘은 프레임 %u\n", frames * 1e9 / (now - start), worst / 1e6, slow);
    start = now; worst = 0; frames = slow = 0;
  }
  return real_present(queue, info);
}

static PFN gdpa(void *device, const char *name);

static PFN hook(const char *name, PFN real) {
#define HOOK(n, slot, fn) if (!strcmp(name, n)) { if (!real) return NULL; slot = (void *)real; return (PFN)fn; }
  HOOK("vkEnumerateDeviceExtensionProperties", real_enum_ext, enum_ext)
  HOOK("vkGetPhysicalDeviceFeatures2", real_features2, features2)
  HOOK("vkGetPhysicalDeviceFeatures2KHR", real_features2, features2)
  HOOK("vkGetPhysicalDeviceProperties2", real_properties2, properties2)
  HOOK("vkGetPhysicalDeviceProperties2KHR", real_properties2, properties2)
  HOOK("vkCreateDevice", real_create_device, create_device)
  HOOK("vkGetDeviceProcAddr", real_gdpa, gdpa)
  HOOK("vkCreateQueryPool", real_create_query_pool, create_query_pool)
#undef HOOK
  return real;
}

static PFN gdpa(void *device, const char *name) {
  if (!strcmp(name, "vkCmdBeginQueryIndexedEXT")) { real_begin_query = (void *)real_gdpa(device, "vkCmdBeginQuery"); return (PFN)begin_query_indexed; }
  if (!strcmp(name, "vkCmdEndQueryIndexedEXT")) { real_end_query = (void *)real_gdpa(device, "vkCmdEndQuery"); return (PFN)end_query_indexed; }
  if (!strcmp(name, "vkCmdBindTransformFeedbackBuffersEXT") || !strcmp(name, "vkCmdBeginTransformFeedbackEXT") ||
      !strcmp(name, "vkCmdEndTransformFeedbackEXT") || !strcmp(name, "vkCmdDrawIndirectByteCountEXT")) return nothing;
  if (!strcmp(name, "vkQueuePresentKHR") && getenv("TEQUILA_VK_FPS")) {
    real_present = (void *)real_gdpa(device, name);
    return real_present ? (PFN)present : NULL;
  }
  return hook(name, real_gdpa(device, name));
}

__attribute__((visibility("default"))) PFN vk_icdGetInstanceProcAddr(void *instance, const char *name) {
  load();
  return real_gipa ? hook(name, real_gipa(instance, name)) : NULL;
}
__attribute__((visibility("default"))) PFN vk_icdGetPhysicalDeviceProcAddr(void *instance, const char *name) {
  load();
  return real_gpdpa ? hook(name, real_gpdpa(instance, name)) : NULL;
}
__attribute__((visibility("default"))) int32_t vk_icdNegotiateLoaderICDInterfaceVersion(uint32_t *version) {
  load();
  return real_negotiate ? real_negotiate(version) : -3;
}

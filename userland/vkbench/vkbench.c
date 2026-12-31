/*
 * vkbench: what a full-screen layer costs this GPU, by kind of target, texture and blending.
 *
 *   vkbench            runs itself once per Turnip mode below (TU_DEBUG is read when the driver loads)
 *   vkbench MODE       one mode
 *
 * Each case draws LAYERS quads over the whole of a 1125x2436 target in one pass and waits for the fence; the best of
 * RUNS is printed. "vkbench: MODE target=.. second=.. blend=.. tex=.. ordered=..: N us a layer, N px/us".
 */
#include <dlfcn.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>
#define VK_NO_PROTOTYPES 1
#include <vulkan/vulkan.h>
#include "shaders.h"

#define ICD "/System/Library/Extensions/NegroniMetal.bundle/libvulkan_freedreno.dylib"
enum { W = 1125, H = 2436, LAYERS = 10, RUNS = 4 };
static const char *const modes[] = { "noconform,sysmem", "noconform,sysmem,noubwc", "noconform,gmem" };

#define FNS(X) X(vkGetDeviceQueue) X(vkCreateImage) X(vkGetImageMemoryRequirements) X(vkAllocateMemory) X(vkBindImageMemory) \
	X(vkCreateImageView) X(vkCreateCommandPool) X(vkAllocateCommandBuffers) X(vkBeginCommandBuffer) X(vkEndCommandBuffer) \
	X(vkCmdPipelineBarrier) X(vkCmdClearColorImage) X(vkCreateFence) X(vkResetFences) X(vkQueueSubmit) X(vkWaitForFences) \
	X(vkCreateShaderModule) X(vkCreateDescriptorSetLayout) X(vkCreatePipelineLayout) X(vkCreateGraphicsPipelines) \
	X(vkCreateSampler) X(vkCreateDescriptorPool) X(vkAllocateDescriptorSets) X(vkUpdateDescriptorSets) \
	X(vkCmdBeginRendering) X(vkCmdEndRendering) X(vkCmdBindPipeline) X(vkCmdBindDescriptorSets) X(vkCmdDraw) \
	X(vkDestroyPipeline) X(vkResetCommandPool) X(vkDeviceWaitIdle)
#define X(n) static PFN_##n n;
FNS(X)
#undef X

static VkDevice dev;
static VkPhysicalDeviceMemoryProperties mp;

#define OK(x) do { VkResult r_ = (x); if (r_ != VK_SUCCESS) { printf("vkbench: FAIL %s = %d\n", #x, r_); exit(1); } } while (0)

static uint64_t now_us(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1000; }

struct image { VkImage image; VkImageView view; };

static struct image make(VkImageTiling tiling, VkImageUsageFlags usage)
{
	struct image i;
	VkImageCreateInfo ii = { .sType = VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO, .imageType = VK_IMAGE_TYPE_2D,
	    .format = VK_FORMAT_B8G8R8A8_UNORM, .extent = { W, H, 1 }, .mipLevels = 1, .arrayLayers = 1,
	    .samples = VK_SAMPLE_COUNT_1_BIT, .tiling = tiling, .usage = usage | VK_IMAGE_USAGE_TRANSFER_DST_BIT };
	OK(vkCreateImage(dev, &ii, NULL, &i.image));
	VkMemoryRequirements r;
	vkGetImageMemoryRequirements(dev, i.image, &r);
	uint32_t type = 0;
	while (type < mp.memoryTypeCount && !(r.memoryTypeBits & (1u << type))) type++;
	VkMemoryAllocateInfo a = { .sType = VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO, .allocationSize = r.size, .memoryTypeIndex = type };
	VkDeviceMemory m;
	OK(vkAllocateMemory(dev, &a, NULL, &m));
	OK(vkBindImageMemory(dev, i.image, m, 0));
	VkImageViewCreateInfo v = { .sType = VK_STRUCTURE_TYPE_IMAGE_VIEW_CREATE_INFO, .image = i.image,
	    .viewType = VK_IMAGE_VIEW_TYPE_2D, .format = ii.format, .subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 } };
	OK(vkCreateImageView(dev, &v, NULL, &i.view));
	return i;
}

static VkShaderModule shader(const uint32_t *code, size_t size)
{
	VkShaderModuleCreateInfo i = { .sType = VK_STRUCTURE_TYPE_SHADER_MODULE_CREATE_INFO, .codeSize = size, .pCode = code };
	VkShaderModule m;
	OK(vkCreateShaderModule(dev, &i, NULL, &m));
	return m;
}

static int bench(const char *mode)
{
	setenv("TU_DEBUG", mode, 1);
	void *h = dlopen(ICD, RTLD_NOW | RTLD_LOCAL);
	PFN_vkGetInstanceProcAddr gipa = h ? (PFN_vkGetInstanceProcAddr)dlsym(h, "vkGetInstanceProcAddr") : NULL;
	if (h && !gipa) gipa = (PFN_vkGetInstanceProcAddr)dlsym(h, "vk_icdGetInstanceProcAddr");
	if (!gipa) { printf("vkbench: FAIL no driver: %s\n", dlerror()); return 1; }
	VkInstance inst;
	VkApplicationInfo app = { .sType = VK_STRUCTURE_TYPE_APPLICATION_INFO, .apiVersion = VK_API_VERSION_1_3 };
	VkInstanceCreateInfo ici = { .sType = VK_STRUCTURE_TYPE_INSTANCE_CREATE_INFO, .pApplicationInfo = &app };
	OK(((PFN_vkCreateInstance)gipa(NULL, "vkCreateInstance"))(&ici, NULL, &inst));
	uint32_t n = 1;
	VkPhysicalDevice pd = VK_NULL_HANDLE;
	((PFN_vkEnumeratePhysicalDevices)gipa(inst, "vkEnumeratePhysicalDevices"))(inst, &n, &pd);
	if (!pd) { printf("vkbench: FAIL no device\n"); return 1; }
	((PFN_vkGetPhysicalDeviceMemoryProperties)gipa(inst, "vkGetPhysicalDeviceMemoryProperties"))(pd, &mp);

	const char *ext[] = { VK_EXT_RASTERIZATION_ORDER_ATTACHMENT_ACCESS_EXTENSION_NAME };
	VkPhysicalDeviceRasterizationOrderAttachmentAccessFeaturesEXT ro = {
	    .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_RASTERIZATION_ORDER_ATTACHMENT_ACCESS_FEATURES_EXT,
	    .rasterizationOrderColorAttachmentAccess = VK_TRUE };
	VkPhysicalDeviceVulkan13Features f13 = { .sType = VK_STRUCTURE_TYPE_PHYSICAL_DEVICE_VULKAN_1_3_FEATURES, .pNext = &ro,
	    .dynamicRendering = VK_TRUE };
	float prio = 1;
	VkDeviceQueueCreateInfo qi = { .sType = VK_STRUCTURE_TYPE_DEVICE_QUEUE_CREATE_INFO, .queueCount = 1, .pQueuePriorities = &prio };
	VkDeviceCreateInfo di = { .sType = VK_STRUCTURE_TYPE_DEVICE_CREATE_INFO, .pNext = &f13, .queueCreateInfoCount = 1,
	    .pQueueCreateInfos = &qi, .enabledExtensionCount = 1, .ppEnabledExtensionNames = ext };
	OK(((PFN_vkCreateDevice)gipa(inst, "vkCreateDevice"))(pd, &di, NULL, &dev));
	PFN_vkGetDeviceProcAddr gdpa = (PFN_vkGetDeviceProcAddr)gipa(inst, "vkGetDeviceProcAddr");
#define X(n) n = (PFN_##n)gdpa(dev, #n); if (!n) { printf("vkbench: FAIL no %s\n", #n); return 1; }
	FNS(X)
#undef X
	VkQueue q;
	vkGetDeviceQueue(dev, 0, 0, &q);

	const VkImageUsageFlags target = VK_IMAGE_USAGE_COLOR_ATTACHMENT_BIT, sampled = VK_IMAGE_USAGE_SAMPLED_BIT;
	/* 0 linear, 1 optimal: tiled, and compressed (UBWC) unless the mode says noubwc */
	struct image targets[2] = { make(VK_IMAGE_TILING_LINEAR, target), make(VK_IMAGE_TILING_OPTIMAL, target | sampled) };
	struct image second = make(VK_IMAGE_TILING_OPTIMAL, target);
	struct image tex[2] = { make(VK_IMAGE_TILING_LINEAR, sampled), make(VK_IMAGE_TILING_OPTIMAL, sampled) };
	VkImage all[] = { targets[0].image, targets[1].image, second.image, tex[0].image, tex[1].image };

	VkSamplerCreateInfo smi = { .sType = VK_STRUCTURE_TYPE_SAMPLER_CREATE_INFO, .magFilter = VK_FILTER_LINEAR, .minFilter = VK_FILTER_LINEAR };
	VkSampler smp;
	OK(vkCreateSampler(dev, &smi, NULL, &smp));
	VkDescriptorSetLayoutBinding bind = { 0, VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 1, VK_SHADER_STAGE_FRAGMENT_BIT, NULL };
	VkDescriptorSetLayoutCreateInfo li = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_LAYOUT_CREATE_INFO, .bindingCount = 1, .pBindings = &bind };
	VkDescriptorSetLayout dsl;
	OK(vkCreateDescriptorSetLayout(dev, &li, NULL, &dsl));
	VkPipelineLayoutCreateInfo pli = { .sType = VK_STRUCTURE_TYPE_PIPELINE_LAYOUT_CREATE_INFO, .setLayoutCount = 1, .pSetLayouts = &dsl };
	VkPipelineLayout pl;
	OK(vkCreatePipelineLayout(dev, &pli, NULL, &pl));
	VkDescriptorPoolSize ps = { VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, 2 };
	VkDescriptorPoolCreateInfo dpi = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_POOL_CREATE_INFO, .maxSets = 2, .poolSizeCount = 1, .pPoolSizes = &ps };
	VkDescriptorPool dp;
	OK(vkCreateDescriptorPool(dev, &dpi, NULL, &dp));
	VkDescriptorSet sets[2];
	for (int t = 0; t < 2; t++) {
		VkDescriptorSetAllocateInfo dai = { .sType = VK_STRUCTURE_TYPE_DESCRIPTOR_SET_ALLOCATE_INFO, .descriptorPool = dp,
		    .descriptorSetCount = 1, .pSetLayouts = &dsl };
		OK(vkAllocateDescriptorSets(dev, &dai, &sets[t]));
		VkDescriptorImageInfo dii = { smp, tex[t].view, VK_IMAGE_LAYOUT_GENERAL };
		VkWriteDescriptorSet w = { .sType = VK_STRUCTURE_TYPE_WRITE_DESCRIPTOR_SET, .dstSet = sets[t], .descriptorCount = 1,
		    .descriptorType = VK_DESCRIPTOR_TYPE_COMBINED_IMAGE_SAMPLER, .pImageInfo = &dii };
		vkUpdateDescriptorSets(dev, 1, &w, 0, NULL);
	}
	VkShaderModule vs = shader(quad_vert, sizeof(quad_vert)), fsSolid = shader(solid_frag, sizeof(solid_frag)),
	    fsTex = shader(tex_frag, sizeof(tex_frag));

	VkCommandPoolCreateInfo cpi = { .sType = VK_STRUCTURE_TYPE_COMMAND_POOL_CREATE_INFO };
	VkCommandPool pool;
	OK(vkCreateCommandPool(dev, &cpi, NULL, &pool));
	VkCommandBufferAllocateInfo cai = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_ALLOCATE_INFO, .commandPool = pool, .commandBufferCount = 1 };
	VkCommandBuffer cb;
	OK(vkAllocateCommandBuffers(dev, &cai, &cb));
	VkFenceCreateInfo fi = { .sType = VK_STRUCTURE_TYPE_FENCE_CREATE_INFO };
	VkFence fence;
	OK(vkCreateFence(dev, &fi, NULL, &fence));
	VkSubmitInfo si = { .sType = VK_STRUCTURE_TYPE_SUBMIT_INFO, .commandBufferCount = 1, .pCommandBuffers = &cb };
	VkCommandBufferBeginInfo begin = { .sType = VK_STRUCTURE_TYPE_COMMAND_BUFFER_BEGIN_INFO };

	OK(vkBeginCommandBuffer(cb, &begin));
	for (unsigned i = 0; i < sizeof(all) / sizeof(all[0]); i++) {
		VkImageMemoryBarrier b = { .sType = VK_STRUCTURE_TYPE_IMAGE_MEMORY_BARRIER, .dstAccessMask = VK_ACCESS_TRANSFER_WRITE_BIT,
		    .newLayout = VK_IMAGE_LAYOUT_GENERAL, .image = all[i], .subresourceRange = { VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1 } };
		vkCmdPipelineBarrier(cb, VK_PIPELINE_STAGE_TOP_OF_PIPE_BIT, VK_PIPELINE_STAGE_TRANSFER_BIT, 0, 0, NULL, 0, NULL, 1, &b);
		VkClearColorValue c = { .float32 = { .2f, .4f, .6f, .5f } };
		vkCmdClearColorImage(cb, all[i], VK_IMAGE_LAYOUT_GENERAL, &c, 1, &b.subresourceRange);
	}
	OK(vkEndCommandBuffer(cb));
	OK(vkQueueSubmit(q, 1, &si, fence));
	OK(vkWaitForFences(dev, 1, &fence, VK_TRUE, 5000000000ull));

	/* target, second attachment, blending, texture (-1 none, 0 linear, 1 optimal), ordered; layers 0 = the clear alone */
	static const struct { int target, second, blend, tex, ordered, layers, load, rect; } cases[] = {
		{ 0, 0, 0, -1, 0, 0 }, { 1, 0, 0, -1, 0, 0 },
		{ 0, 0, 0, -1, 0, LAYERS }, { 1, 0, 0, -1, 0, LAYERS },
		{ 0, 0, 1, -1, 0, LAYERS }, { 1, 0, 1, -1, 0, LAYERS },
		{ 0, 0, 0, 0, 0, LAYERS }, { 0, 0, 0, 1, 0, LAYERS }, { 1, 0, 0, 1, 0, LAYERS },
		{ 0, 0, 1, 0, 0, LAYERS }, { 0, 0, 1, 1, 0, LAYERS }, { 1, 0, 1, 0, 0, LAYERS }, { 1, 0, 1, 1, 0, LAYERS },
		{ 0, 1, 1, 1, 0, LAYERS }, { 1, 1, 1, 1, 0, LAYERS },
		{ 0, 1, 1, 1, 1, LAYERS }, { 1, 1, 1, 1, 1, LAYERS },
		/* as CoreAnimation goes on with a frame: keep what is there, clear the second; whole, or a square of 64 or 256 */
		{ 0, 1, 1, 1, 1, 1, 1, 0 }, { 0, 1, 1, 1, 1, 4, 1, 0 }, { 0, 1, 1, 1, 1, 2, 1, 64 }, { 0, 1, 1, 1, 1, 2, 1, 256 },
		{ 0, 1, 1, 1, 1, 60, 1, 256 }, { 1, 1, 1, 1, 1, 1, 1, 0 }, { 1, 1, 1, 1, 1, 4, 1, 0 }, { 1, 1, 1, 1, 1, 2, 1, 64 },
	};
	uint64_t clear_us[2] = { 0, 0 };
	for (unsigned c = 0; c < sizeof(cases) / sizeof(cases[0]); c++) {
		const int layers = cases[c].layers;
		VkPipeline pipe = VK_NULL_HANDLE;
		VkFormat fmts[2] = { VK_FORMAT_B8G8R8A8_UNORM, VK_FORMAT_B8G8R8A8_UNORM };
		if (layers) {
			VkPipelineShaderStageCreateInfo st[2] = {
			    { .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_VERTEX_BIT, .module = vs, .pName = "main" },
			    { .sType = VK_STRUCTURE_TYPE_PIPELINE_SHADER_STAGE_CREATE_INFO, .stage = VK_SHADER_STAGE_FRAGMENT_BIT,
			      .module = cases[c].tex < 0 ? fsSolid : fsTex, .pName = "main" } };
			VkPipelineVertexInputStateCreateInfo vi = { .sType = VK_STRUCTURE_TYPE_PIPELINE_VERTEX_INPUT_STATE_CREATE_INFO };
			VkPipelineInputAssemblyStateCreateInfo ia = { .sType = VK_STRUCTURE_TYPE_PIPELINE_INPUT_ASSEMBLY_STATE_CREATE_INFO,
			    .topology = VK_PRIMITIVE_TOPOLOGY_TRIANGLE_STRIP };
			VkViewport vp = { 0, 0, W, H, 0, 1 };
			VkRect2D sc = { { 0, 0 }, { W, H } };
			if (cases[c].rect) sc = (VkRect2D){ { 300, 700 }, { (uint32_t)cases[c].rect, (uint32_t)cases[c].rect } };
			VkPipelineViewportStateCreateInfo vps = { .sType = VK_STRUCTURE_TYPE_PIPELINE_VIEWPORT_STATE_CREATE_INFO,
			    .viewportCount = 1, .pViewports = &vp, .scissorCount = 1, .pScissors = &sc };
			VkPipelineRasterizationStateCreateInfo rs = { .sType = VK_STRUCTURE_TYPE_PIPELINE_RASTERIZATION_STATE_CREATE_INFO, .lineWidth = 1 };
			VkPipelineMultisampleStateCreateInfo ms = { .sType = VK_STRUCTURE_TYPE_PIPELINE_MULTISAMPLE_STATE_CREATE_INFO,
			    .rasterizationSamples = VK_SAMPLE_COUNT_1_BIT };
			/* premultiplied "over", as CoreAnimation blends; the second attachment is bound and not written */
			VkPipelineColorBlendAttachmentState at[2] = { { cases[c].blend, VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA,
			    VK_BLEND_OP_ADD, VK_BLEND_FACTOR_ONE, VK_BLEND_FACTOR_ONE_MINUS_SRC_ALPHA, VK_BLEND_OP_ADD, 15 }, { 0 } };
			VkPipelineColorBlendStateCreateInfo cbs = { .sType = VK_STRUCTURE_TYPE_PIPELINE_COLOR_BLEND_STATE_CREATE_INFO,
			    .flags = cases[c].ordered ? VK_PIPELINE_COLOR_BLEND_STATE_CREATE_RASTERIZATION_ORDER_ATTACHMENT_ACCESS_BIT_EXT : 0,
			    .attachmentCount = 1u + (uint32_t)cases[c].second, .pAttachments = at };
			VkPipelineRenderingCreateInfo pr = { .sType = VK_STRUCTURE_TYPE_PIPELINE_RENDERING_CREATE_INFO,
			    .colorAttachmentCount = cbs.attachmentCount, .pColorAttachmentFormats = fmts };
			VkGraphicsPipelineCreateInfo gp = { .sType = VK_STRUCTURE_TYPE_GRAPHICS_PIPELINE_CREATE_INFO, .pNext = &pr, .stageCount = 2,
			    .pStages = st, .pVertexInputState = &vi, .pInputAssemblyState = &ia, .pViewportState = &vps, .pRasterizationState = &rs,
			    .pMultisampleState = &ms, .pColorBlendState = &cbs, .layout = pl };
			OK(vkCreateGraphicsPipelines(dev, VK_NULL_HANDLE, 1, &gp, NULL, &pipe));
		}
		uint64_t best = UINT64_MAX;
		for (int run = 0; run < RUNS; run++) {
			OK(vkResetCommandPool(dev, pool, 0));
			OK(vkBeginCommandBuffer(cb, &begin));
			VkRenderingAttachmentInfo ra[2] = { { .sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = targets[cases[c].target].view,
			    .imageLayout = VK_IMAGE_LAYOUT_GENERAL, .loadOp = cases[c].load ? VK_ATTACHMENT_LOAD_OP_LOAD : VK_ATTACHMENT_LOAD_OP_CLEAR, .storeOp = VK_ATTACHMENT_STORE_OP_STORE },
			    { .sType = VK_STRUCTURE_TYPE_RENDERING_ATTACHMENT_INFO, .imageView = second.view, .imageLayout = VK_IMAGE_LAYOUT_GENERAL,
			    .loadOp = cases[c].load ? VK_ATTACHMENT_LOAD_OP_CLEAR : VK_ATTACHMENT_LOAD_OP_DONT_CARE, .storeOp = VK_ATTACHMENT_STORE_OP_DONT_CARE } };
			VkRenderingInfo ri = { .sType = VK_STRUCTURE_TYPE_RENDERING_INFO, .renderArea = { { 0, 0 }, { W, H } }, .layerCount = 1,
			    .colorAttachmentCount = 1u + (uint32_t)cases[c].second, .pColorAttachments = ra };
			vkCmdBeginRendering(cb, &ri);
			if (layers) {
				vkCmdBindPipeline(cb, VK_PIPELINE_BIND_POINT_GRAPHICS, pipe);
				vkCmdBindDescriptorSets(cb, VK_PIPELINE_BIND_POINT_GRAPHICS, pl, 0, 1, &sets[cases[c].tex > 0], 0, NULL);
				for (int l = 0; l < layers; l++) vkCmdDraw(cb, 4, 1, 0, 0);
			}
			vkCmdEndRendering(cb);
			OK(vkEndCommandBuffer(cb));
			OK(vkResetFences(dev, 1, &fence));
			uint64_t t = now_us();
			OK(vkQueueSubmit(q, 1, &si, fence));
			OK(vkWaitForFences(dev, 1, &fence, VK_TRUE, 5000000000ull));
			t = now_us() - t;
			if (t < best) best = t;
		}
		if (!layers) clear_us[cases[c].target] = best;
		if (cases[c].load) {
			printf("vkbench: %s target=%s kept, second cleared, %d draws of %d: %llu us in all\n", mode,
			    cases[c].target ? "optimal" : "linear", layers, cases[c].rect, best);
			fflush(stdout);
			vkDestroyPipeline(dev, pipe, NULL);
			continue;
		}
		uint64_t base = clear_us[cases[c].target], each = layers ? (best > base ? best - base : 0) / (uint64_t)layers : best;
		printf("vkbench: %s target=%s second=%d blend=%d tex=%s ordered=%d: %llu us a %s, %llu px/us\n", mode,
		    cases[c].target ? "optimal" : "linear", cases[c].second, cases[c].blend,
		    cases[c].tex < 0 ? "none" : cases[c].tex ? "optimal" : "linear", cases[c].ordered, each, layers ? "layer" : "clear",
		    each ? (uint64_t)W * H / each : 0);
		fflush(stdout);
		if (pipe) vkDestroyPipeline(dev, pipe, NULL);
	}
	vkDeviceWaitIdle(dev);
	return 0;
}

int main(int argc, char **argv)
{
	if (argc > 1) return bench(argv[1]);
	for (unsigned m = 0; m < sizeof(modes) / sizeof(modes[0]); m++) {
		pid_t pid = fork();
		if (pid == 0) {
			execl(argv[0], argv[0], modes[m], NULL);
			_exit(127);
		}
		int status = 0;
		waitpid(pid, &status, 0);
		if (status) printf("vkbench: %s ended with status %#x\n", modes[m], status);
	}
	printf("vkbench: done\n");
	return 0;
}

"""0186 on the host: the pool's allocator, and large pages in the GPU's page tables against a walk of them."""
from pathlib import Path
import re
import subprocess
import tempfile
import unittest
ROOT = Path(__file__).resolve().parents[1]
PATCH = ROOT / 'xnu/patches/0186-spes-contiguous-gpu-memory.patch'
XNU = ROOT / 'research/gpu-buildtree/xnu'

HEAD = r'''
#include <assert.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
'''


def run(code):
    with tempfile.TemporaryDirectory() as d:
        c = Path(d) / 't.c'
        c.write_text(code)
        subprocess.run(['cc', '-std=gnu11', '-O1', '-g', '-fsanitize=address,undefined', '-Wall', '-Wno-unused-function',
                        str(c), '-o', d + '/t'], check=True)
        subprocess.run([d + '/t'], check=True)


@unittest.skipUnless((XNU / 'iokit/Kernel/arm/SpesPool.cpp').exists(), 'needs the patched XNU tree')
class PoolTests(unittest.TestCase):
    def test_allocator(self):
        body = (XNU / 'iokit/Kernel/arm/SpesPool.cpp').read_text()
        body = body.split('/* [pool]', 1)[1].split('*/', 1)[1].split('/* [/pool] */')[0]
        run(HEAD + body + r'''
int main(void){
 static struct {int first;uint32_t n;} live[4096]; unsigned count=0; static uint8_t mine[10240];
 srand(1);
 for(int round=0;round<60000;++round){
  struct spes_pool *p=&gPools[1];
  if(count<4096 && (rand()&3)){
   uint32_t n=rand()%8==0?32u+(uint32_t)rand()%200u:1u+(uint32_t)rand()%31u;
   int f=pool_take(p,n);
   if(f<0){ if(count){--count;for(uint32_t i=0;i<live[count].n;++i)mine[(uint32_t)live[count].first+i]=0;pool_give(p,(uint32_t)live[count].first,live[count].n);} continue; }
   assert((uint32_t)f+n<=p->units); if(n>=32)assert(f%32==0);
   for(uint32_t i=0;i<n;++i){assert(!mine[(uint32_t)f+i]);mine[(uint32_t)f+i]=1;}
   live[count].first=f;live[count++].n=n;
  }else if(count){
   unsigned k=(unsigned)rand()%count;for(uint32_t i=0;i<live[k].n;++i)mine[(uint32_t)live[k].first+i]=0;
   pool_give(p,(uint32_t)live[k].first,live[k].n);live[k]=live[--count];
  }
 }
 while(count){--count;pool_give(&gPools[1],(uint32_t)live[count].first,live[count].n);}
 assert(gPools[1].used==0 && pool_take(&gPools[1],6144)==0 && pool_take(&gPools[1],1)<0 && pool_take(&gPools[0],0)<0);
 assert(gPools[0].base+gPools[0].units*POOL_UNIT==0xE0000000ull && gPools[1].base+gPools[1].units*POOL_UNIT==gPools[0].base);
 return 0;}
''')

    def test_no_phystokv_of_pool_memory(self):
        # 0188: it panics for memory that is not XNU's; a submission from a 2 MiB block was refused
        gpu = (XNU / 'bsd/dev/spes_gpu_backend.h').read_text()
        service = (XNU / 'iokit/Kernel/arm/RedwoodGPU.cpp').read_text()
        calls = [l for t in (gpu, service) for l in t.splitlines() if re.search(r'phystokv\((?!uint64_t)', l)]
        self.assertEqual(len(calls), 2, calls)
        for line in calls:
            self.assertRegex(line, r'pool *(!= 0)? *\? *pool *: *\(vm_offset_t\) *phystokv')
        submit = gpu[gpu.index('uint32_t redwood_gpu_submit('):]
        self.assertNotIn('spes_gpu_leaf(', submit)

    def test_page_tables(self):
        source = (XNU / 'bsd/dev/spes_gpu_backend.h').read_text()
        start = source.index('#define SPES_GPU_BASE')
        end = source.index('bool redwood_gpu_mapped(void)')
        maps = source[start:end]
        # what is between that needs hardware goes
        maps = maps.replace(re.search(r'void redwood_gpu_stop\(void\) \{.*?\n\}\n', maps, re.S).group(), '')
        a = maps.index('bool redwood_gpu_recover'); b = maps.index('static int spes_gpu_owner')
        maps = maps[:a] + 'static unsigned syncs; static bool spes_gpu_backend_sync(void){++syncs;return true;}\n' + maps[b:]
        unmap = re.search(r'bool redwood_gpu_unmap\(.*?\n\}\n', source, re.S).group()
        free = re.search(r'void redwood_gpu_address_free\(.*?\n\}\n', source, re.S).group()
        run(HEAD + r'''
typedef uintptr_t vm_offset_t; typedef size_t vm_size_t; typedef uintptr_t addr64_t;
#define PAGE_SIZE 16384
#define PAGE_MASK 16383
#define KMA_DATA 0
#define KMA_ZERO 0
#define KMA_PERMANENT 0
#define VM_KERN_MEMORY_IOKIT 0
#define KERN_SUCCESS 0
static int kernel_map,kernel_pmap;
static void *pages[4096];static unsigned npages;
static int kmem_alloc_contig(int k,vm_offset_t *p,size_t n,unsigned m,int a,int b,int f,int t){(void)k;(void)m;(void)a;(void)b;(void)f;(void)t;
 assert(npages<4096);pages[npages]=calloc(1,n);*p=(vm_offset_t)pages[npages++];return 0;}
static uint64_t pmap_find_phys(int p,addr64_t v){(void)p;for(unsigned i=0;i<npages;++i)if((addr64_t)pages[i]==v)return 0x40000u+i;assert(0);}
#define ptoa_64(p) ((uint64_t)(p)<<14)
static void to_memory(vm_offset_t p,vm_size_t n){(void)p;(void)n;}
''' + maps + unmap + free + r'''
static uint64_t walk(uint64_t va,uint64_t *attr){
 uint64_t l2=sg.l2[(va-SPES_GPU_BASE)>>21];
 if((l2&3)==1){assert(!(l2&0x1ff000));*attr=l2&0xfff;return (l2&0xfffe00000ull)|(va&0x1fffff);}
 if((l2&3)!=3)return 0;
 uint64_t *t=pages[((l2&0xffffff000ull)>>14)-0x40000u];
 uint64_t e=t[(va>>12)&511];if((e&3)!=3)return 0;
 if(e>>52&1){ /* all sixteen must agree */
  uint64_t *g=&t[(va>>12)&511&~15u];
  for(int i=0;i<16;++i)assert(g[i]==g[0]+((uint64_t)i<<12) && !((g[0]>>12)&15));
 }
 *attr=(e&0xffe)|1;return (e&0xffffff000ull)|(va&0xfff);
}
int main(void){
 sg.ready=true;sg.cacheable=true;sg.large=true;sg.l2=calloc(1024,8);srand(2);
 struct {uint64_t va,size,pa[8],len[8];int runs;bool ro;} live[300];unsigned n=0;memset(live,0,sizeof live);
 for(int round=0;round<4000;++round){
  if(n<300&&(rand()%3)){
   int runs=1+rand()%4;uint64_t size=0;live[n].runs=runs;live[n].ro=rand()&1;
   for(int r=0;r<runs;++r){
    uint64_t len=((uint64_t)(1+rand()%(rand()%4?40:1500)))<<12,align=(uint64_t[]){4096,65536,1<<21}[rand()%3];
    live[n].len[r]=len;live[n].pa[r]=(0x100000000ull+((uint64_t)rand()<<12)%0x80000000ull)&~(align-1);size+=len;}
   uint64_t va=redwood_gpu_address(size);if(!va)continue;
   live[n].va=va;live[n].size=size;uint64_t at=va;
   for(int r=0;r<runs;++r){assert(redwood_gpu_map_run(at,live[n].pa[r],live[n].len[r],live[n].ro));at+=live[n].len[r];}
   ++n;
  }else if(n){unsigned k=(unsigned)rand()%n;uint64_t a;
   assert(redwood_gpu_unmap(live[k].va,live[k].size));
   for(uint64_t o=0;o<live[k].size;o+=4096)assert(!walk(live[k].va+o,&a) && !spes_gpu_physical(live[k].va+o));
   redwood_gpu_address_free(live[k].va,live[k].size);live[k]=live[--n];}
  if(round%50==0)for(unsigned k=0;k<n;++k){uint64_t at=live[k].va;for(int r=0;r<live[k].runs;++r)for(uint64_t o=0;o<live[k].len[r];o+=4096,at+=4096){
   uint64_t a=0;assert(walk(at,&a)==live[k].pa[r]+o);assert(spes_gpu_physical(at+12)==live[k].pa[r]+o+12);assert((a&~2ull)==(0xe45ull|(live[k].ro?0x80:0)));}}
 }
 assert(sg_contig.blocks>100 && sg_contig.runs16>1000);
 assert(!redwood_gpu_map_run(SPES_GPU_BASE+SPES_GPU_SIZE,0x100000000ull,4096,false));
 return 0;}
''')


if __name__ == '__main__':
    unittest.main()

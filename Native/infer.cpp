// One prompt per process. Never pass chat text through arguments or a shell.
#include "llama.h"
#include <algorithm>
#include <cstdint>
#include <iostream>
#include <iterator>
#include <memory>
#include <string>
#include <vector>

int main(int argc, char** argv) {
    if (argc != 2) return 2;
    std::string prompt((std::istreambuf_iterator<char>(std::cin)), {});
    if (prompt.empty() || prompt.size()>65536) return 3;
    llama_log_set([](ggml_log_level, const char*, void*){}, nullptr);
    llama_backend_init();
    auto params=llama_model_default_params();
    params.n_gpu_layers=0;
    params.use_mmap=true;
    std::unique_ptr<llama_model, decltype(&llama_model_free)> model(
        llama_model_load_from_file(argv[1],params), llama_model_free);
    if(!model) return 4;
    const auto* vocab=llama_model_get_vocab(model.get());
    auto required=-llama_tokenize(vocab,prompt.data(),prompt.size(),nullptr,0,false,true);
    if(required<1 || required>8192) return 5;
    std::vector<llama_token> tokens(required);
    if(llama_tokenize(vocab,prompt.data(),prompt.size(),tokens.data(),required,false,true)!=required) return 5;
    auto config=llama_context_default_params();
    constexpr int max_answer=224;
    config.n_ctx=std::max(512,required+max_answer+8);
    config.n_batch=std::min(256,required);
    config.n_ubatch=config.n_batch;
    config.n_threads=config.n_threads_batch=4;
    config.no_perf=true;
    std::unique_ptr<llama_context,decltype(&llama_free)> ctx(
        llama_init_from_model(model.get(),config),llama_free);
    if(!ctx) return 6;
    auto* chain=llama_sampler_chain_init(llama_sampler_chain_default_params());
    std::unique_ptr<llama_sampler,decltype(&llama_sampler_free)> sampler(chain,llama_sampler_free);
    llama_sampler_chain_add(chain,llama_sampler_init_penalties(64,1.09f,0.f,0.f));
    llama_sampler_chain_add(chain,llama_sampler_init_top_k(20));
    llama_sampler_chain_add(chain,llama_sampler_init_top_p(0.84f,1));
    llama_sampler_chain_add(chain,llama_sampler_init_temp(0.50f));
    llama_sampler_chain_add(chain,llama_sampler_init_dist(LLAMA_DEFAULT_SEED));
    for(int offset=0;offset<required;){
        int n=std::min<int>(config.n_batch,required-offset);
        if(llama_decode(ctx.get(),llama_batch_get_one(tokens.data()+offset,n))!=0) return 7;
        offset+=n;
    }
    for(int i=0;i<max_answer;i++){
        auto token=llama_sampler_sample(chain,ctx.get(),-1);
        if(llama_vocab_is_eog(vocab,token)) break;
        char piece[4096];
        int count=llama_token_to_piece(vocab,token,piece,sizeof(piece),0,false);
        if(count<0) return 8;
        std::cout.write(piece,count);
        if(llama_decode(ctx.get(),llama_batch_get_one(&token,1))!=0) return 9;
    }
    std::cout.flush();
    return 0;
}

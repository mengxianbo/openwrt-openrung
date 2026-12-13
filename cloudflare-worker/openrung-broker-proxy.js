const UPSTREAM_HOST = "broker.openrung.org";

export default {
  async fetch(request, env, ctx) {
    try {
      // 获取客户端原始请求地址
      const incomingUrl = new URL(request.url);

      // 构造官方 Broker 上游地址
      const upstreamUrl = new URL(incomingUrl);

      upstreamUrl.protocol = "https:";
      upstreamUrl.hostname = UPSTREAM_HOST;
      upstreamUrl.port = "";

      // 保留原始路径、查询参数、请求方法、
      // 请求头、请求正文及 WebSocket 请求属性
      const upstreamRequest = new Request(
        upstreamUrl.toString(),
        request
      );

      // 转发到官方 Broker
      const response = await fetch(upstreamRequest);

      // 原样返回上游响应
      return response;

    } catch (error) {
      return new Response(
        "OpenRung Reverse Proxy Error: " + error.message,
        {
          status: 502,
          headers: {
            "Content-Type": "text/plain; charset=utf-8",
            "Cache-Control": "no-store"
          }
        }
      );
    }
  }
};
